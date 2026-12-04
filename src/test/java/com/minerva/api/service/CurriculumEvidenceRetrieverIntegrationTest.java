package com.minerva.api.service;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.anyList;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.util.ArrayList;
import java.util.List;

import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.Assumptions;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.core.io.ClassPathResource;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
import org.springframework.jdbc.datasource.init.ResourceDatabasePopulator;
import org.testcontainers.DockerClientFactory;
import org.testcontainers.postgresql.PostgreSQLContainer;
import org.testcontainers.utility.DockerImageName;

import com.minerva.api.dto.RagDtos;
import com.minerva.api.externalService.VectorSupport;

import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/** Ejecuta la recuperación completa contra un PostgreSQL real con pgvector. */
class CurriculumEvidenceRetrieverIntegrationTest {
    private static PostgreSQLContainer postgres;
    private static JdbcTemplate jdbc;
    private static final ObjectMapper MAPPER = new ObjectMapper();

    private AiServiceClient aiClient;
    private CurriculumEvidenceRetriever retriever;

    @BeforeAll
    static void startDatabase() {
        Assumptions.assumeTrue(DockerClientFactory.instance().isDockerAvailable(),
                "Docker no disponible");
        postgres = new PostgreSQLContainer(
                DockerImageName.parse("pgvector/pgvector:pg17"));
        postgres.start();
        DriverManagerDataSource dataSource = new DriverManagerDataSource(
                postgres.getJdbcUrl(), postgres.getUsername(), postgres.getPassword());
        jdbc = new JdbcTemplate(dataSource);
        jdbc.execute("CREATE TABLE grupo (id VARCHAR(255) PRIMARY KEY)");
        jdbc.execute("CREATE TABLE documentos (id VARCHAR(128) PRIMARY KEY, original_filename TEXT)");
        for (String script : List.of(
                "db/migration/V23__add_rag_knowledge.sql",
                "db/migration/V28__add_group_curriculum_embeddings.sql")) {
            new ResourceDatabasePopulator(new ClassPathResource(script))
                    .execute(dataSource);
        }
    }

    @AfterAll
    static void stopDatabase() {
        if (postgres != null) {
            postgres.stop();
        }
    }

    @BeforeEach
    void setUp() {
        jdbc.execute("TRUNCATE conocimiento_curriculo_grupo, conocimiento_grupo, documentos, grupo CASCADE");
        jdbc.update("INSERT INTO grupo (id) VALUES ('G1'), ('G2')");
        jdbc.update("INSERT INTO documentos (id, original_filename) VALUES ('D1', 'guia.pdf')");
        aiClient = mock(AiServiceClient.class);
        // Cada concepto se proyecta sobre el eje 0 para controlar la distancia.
        when(aiClient.embed(anyList())).thenAnswer(invocation -> {
            List<String> texts = invocation.getArgument(0);
            return new RagDtos.Embedding("test",
                    texts.stream().map(text -> axis(0, 1.0, 0, 0.0)).toList());
        });
        retriever = new CurriculumEvidenceRetriever(
                jdbc, new GroupCurriculumEmbeddingService(aiClient, jdbc));
    }

    @Test
    void prefersLexicalDefinitionWithNeighborContext() throws Exception {
        chunk("G1", 0, "Introducción previa al marco.", axis(1, 1.0, 0, 0));
        chunk("G1", 1, "Scrum es un marco de trabajo liviano.", axis(1, 1.0, 0, 0));
        chunk("G1", 2, "Texto posterior sobre eventos.", axis(1, 1.0, 0, 0));

        List<RagDtos.CurriculumMatch> matches =
                retriever.retrieve("G1", tree("C1", "Scrum"));

        assertEquals(1, matches.size());
        RagDtos.CurriculumMatch match = matches.getFirst();
        assertEquals("LEXICA_DEFINICION", match.origen());
        assertEquals("C1", match.nodoId());
        assertEquals(1, match.indiceFragmento());
        assertEquals("Introducción previa al marco.", match.textoAnterior());
        assertEquals("Texto posterior sobre eventos.", match.textoPosterior());
        verify(aiClient, times(0)).embed(anyList());
    }

    @Test
    void fallsBackToVectorNeighborsOrderedByDistanceAndThreshold() throws Exception {
        chunk("G1", 0, "Tablero visual de flujo.", axis(0, 1.0, 1, 0.0));
        chunk("G1", 1, "Límites de trabajo en curso.", axis(0, 0.8, 1, 0.6));
        chunk("G1", 2, "Contenido sin relación.", axis(1, 1.0, 0, 0.0));

        List<RagDtos.CurriculumMatch> matches =
                retriever.retrieve("G1", tree("TEMP-9", "Kanban"));

        assertEquals(2, matches.size());
        assertEquals("VECTORIAL", matches.getFirst().origen());
        assertEquals(0, matches.getFirst().indiceFragmento());
        assertEquals(1, matches.get(1).indiceFragmento());
        assertTrue(matches.getFirst().distancia() < matches.get(1).distancia());
        assertEquals("TEMP-9", matches.getFirst().nodoId());
    }

    @Test
    void combinesLexicalMentionsWithVectorWhenNoDefinition() throws Exception {
        chunk("G1", 0, "Se aplica Scrum en equipos pequeños.", axis(1, 1.0, 0, 0));
        chunk("G1", 1, "Marco liviano de trabajo.", axis(0, 1.0, 1, 0.0));

        List<RagDtos.CurriculumMatch> matches =
                retriever.retrieve("G1", tree("C1", "Scrum"));

        assertEquals("LEXICA", matches.getFirst().origen());
        assertTrue(matches.stream().anyMatch(m -> "VECTORIAL".equals(m.origen())));
    }

    @Test
    void ignoresChunksFromOtherGroups() throws Exception {
        chunk("G2", 0, "Scrum es un marco de trabajo.", axis(0, 1.0, 1, 0.0));

        assertTrue(retriever.retrieve("G1", tree("C1", "Scrum")).isEmpty());
    }

    @Test
    void limitsCandidatesToFivePerConcept() throws Exception {
        for (int index = 0; index < 8; index++) {
            chunk("G1", index, "Fragmento numero " + index + " sobre flujo.",
                    axis(0, 1.0, 1, 0.01 * index));
        }

        assertEquals(5, retriever.retrieve("G1", tree("C1", "Kanban")).size());
    }

    @Test
    void reusesGroupEmbeddingsOnSecondRun() throws Exception {
        chunk("G1", 0, "Tablero visual de flujo.", axis(0, 1.0, 1, 0.0));

        retriever.retrieve("G1", tree("C1", "Kanban"));
        retriever.retrieve("G1", tree("C1", "Kanban"));

        verify(aiClient, times(1)).embed(anyList());
        assertEquals(1, jdbc.queryForObject(
                "SELECT count(*) FROM conocimiento_curriculo_grupo WHERE id_grupo = 'G1'",
                Integer.class));
    }

    @Test
    void returnsNothingWithoutSourcesOrConcepts() throws Exception {
        assertTrue(retriever.retrieve("G1", tree("C1", "Scrum")).isEmpty());
        assertTrue(retriever.retrieve("G1", MAPPER.readTree("{}")).isEmpty());
    }

    private static void chunk(String group, int index, String text, List<Double> embedding) {
        jdbc.update("""
                INSERT INTO conocimiento_grupo (id, id_grupo, id_documento, indice_fragmento,
                    texto, embedding, modelo_embedding)
                VALUES (?, ?, 'D1', ?, ?, CAST(? AS vector), 'test')
                """,
                group + "-" + index, group, index, text, VectorSupport.literal(embedding));
    }

    /** Vector unitario en el plano (a, b) de 768 dimensiones, normalizado. */
    private static List<Double> axis(int a, double wa, int b, double wb) {
        double norm = Math.sqrt(wa * wa + wb * wb);
        List<Double> vector = new ArrayList<>(
                java.util.Collections.nCopies(VectorSupport.EMBEDDING_DIMENSIONS, 0.0));
        vector.set(a, wa / norm);
        if (wb != 0.0) {
            vector.set(b, wb / norm);
        }
        return vector;
    }

    private static JsonNode tree(String conceptId, String name) throws Exception {
        return MAPPER.readTree("""
                {"id":"M","tipo":"materia","nombre":"M","hijos":[
                  {"id":"U","tipo":"unidad","nombre":"U","hijos":[
                    {"id":"T","tipo":"tema","nombre":"T","hijos":[
                      {"id":"%s","tipo":"concepto","nombre":"%s","hijos":[]}]}]}]}
                """.formatted(conceptId, name));
    }
}
