package com.minerva.api.service;

import java.util.List;
import java.util.ArrayList;
import java.util.UUID;
import java.util.stream.Collectors;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.multipart.MultipartFile;

import com.minerva.api.dto.RagDtos;
import com.minerva.api.dto.MateriaDTO;
import com.minerva.api.dto.UnidadDTO;
import com.minerva.api.dto.TemaDTO;
import com.minerva.api.dto.ConceptoDTO;

import lombok.RequiredArgsConstructor;

@Service
@RequiredArgsConstructor
public class RagKnowledgeService {
    private static final int EMBEDDING_DIMENSIONS = 768;
    private static final int DEFAULT_TOP_K = 5;

    private final AiServiceClient aiServiceClient;
    private final JdbcTemplate jdbcTemplate;

    private record CurriculumVectorNode(
            String tipoNodo,
            String nodoId,
            String ruta,
            String texto) {
    }

    @Transactional
    public int ingest(String grupoId, String documentoId, MultipartFile file) {
        RagDtos.Ingestion ingestion = aiServiceClient.ingestDocument(file);
        jdbcTemplate.update(
                "DELETE FROM conocimiento_grupo WHERE id_grupo = ? AND id_documento = ?",
                grupoId,
                documentoId);

        for (RagDtos.Chunk chunk : ingestion.chunks()) {
            validateDimensions(chunk.embedding());
            jdbcTemplate.update(
                    """
                    INSERT INTO conocimiento_grupo (
                        id, id_grupo, id_documento, indice_fragmento,
                        texto, embedding, modelo_embedding
                    ) VALUES (?, ?, ?, ?, ?, CAST(? AS vector), ?)
                    """,
                    UUID.randomUUID().toString(),
                    grupoId,
                    documentoId,
                    chunk.index(),
                    chunk.text(),
                    vectorLiteral(chunk.embedding()),
                    ingestion.model());
        }
        return ingestion.chunks().size();
    }

    @Transactional(readOnly = true)
    public List<RagDtos.SearchResult> search(String grupoId, String query) {
        return search(grupoId, query, DEFAULT_TOP_K);
    }

    @Transactional
    public void delete(String grupoId, String documentoId) {
        jdbcTemplate.update(
                "DELETE FROM conocimiento_grupo WHERE id_grupo = ? AND id_documento = ?",
                grupoId,
                documentoId);
    }

    @Transactional
    public int ingestCurriculum(
            MateriaDTO materia,
            String documentoId) {
        if (materia == null
                || materia.getId() == null
                || materia.getUnidades() == null) {
            return 0;
        }
        jdbcTemplate.update(
                "DELETE FROM conocimiento_materia WHERE id_materia = ?",
                materia.getId());

        List<CurriculumVectorNode> nodes = new ArrayList<>();
        for (UnidadDTO unidad : materia.getUnidades()) {
            if (unidad == null || blank(unidad.getNombre())) continue;
            String unitId = identifier(unidad.getId());
            String unitText = "Unidad: " + unidad.getNombre();
            nodes.add(new CurriculumVectorNode(
                    "UNIDAD", unitId, unitText, unitText));
            if (unidad.getTemas() == null) continue;
            for (TemaDTO tema : unidad.getTemas()) {
                if (tema == null || blank(tema.getNombre())) continue;
                String topicId = identifier(tema.getId());
                String topicPath = unitText + " / Tema: " + tema.getNombre();
                nodes.add(new CurriculumVectorNode(
                        "TEMA", topicId, topicPath, topicPath));
                if (tema.getConceptos() == null) continue;
                for (ConceptoDTO concepto : tema.getConceptos()) {
                    if (concepto == null || blank(concepto.getNombre())) continue;
                    String conceptId = identifier(concepto.getId());
                    String conceptPath = topicPath + " / Concepto: "
                            + concepto.getNombre();
                    nodes.add(new CurriculumVectorNode(
                            "CONCEPTO", conceptId, conceptPath, conceptPath));
                }
            }
        }

        if (nodes.isEmpty()) return 0;
        String model = null;
        int inserted = 0;
        for (int from = 0; from < nodes.size(); from += 32) {
            int to = Math.min(from + 32, nodes.size());
            List<CurriculumVectorNode> batch = nodes.subList(from, to);
            RagDtos.Embedding response = aiServiceClient.embed(
                    batch.stream()
                            .map(CurriculumVectorNode::texto)
                            .toList());
            model = response.model();
            if (response.embeddings().size() != batch.size()) {
                throw new IllegalStateException(
                        "La cantidad de embeddings curriculares no coincide.");
            }
            for (int index = 0; index < batch.size(); index++) {
                CurriculumVectorNode node = batch.get(index);
                List<Double> embedding = response.embeddings().get(index);
                validateDimensions(embedding);
                jdbcTemplate.update(
                        """
                        INSERT INTO conocimiento_materia (
                            id, id_materia, id_documento, tipo_nodo, id_nodo,
                            ruta, texto, embedding, modelo_embedding
                        ) VALUES (?, ?, ?, ?, ?, ?, ?, CAST(? AS vector), ?)
                        """,
                        UUID.randomUUID().toString(),
                        materia.getId(),
                        documentoId,
                        node.tipoNodo(),
                        node.nodoId(),
                        node.ruta(),
                        node.texto(),
                        vectorLiteral(embedding),
                        model);
                inserted++;
            }
        }
        return inserted;
    }

    private static boolean blank(String value) {
        return value == null || value.isBlank();
    }

    private static String identifier(String value) {
        return blank(value) ? UUID.randomUUID().toString() : value;
    }

    @Transactional(readOnly = true)
    public List<RagDtos.SearchResult> search(
            String grupoId,
            String query,
            int topK) {
        if (query == null || query.isBlank() || topK < 1) {
            return List.of();
        }
        List<Double> vector = aiServiceClient.embed(query).embeddings().getFirst();
        validateDimensions(vector);
        String literal = vectorLiteral(vector);

        return jdbcTemplate.query(
                """
                SELECT c.id_documento, d.original_filename, c.indice_fragmento,
                       c.texto, c.embedding <=> CAST(? AS vector) AS distancia
                FROM conocimiento_grupo c
                JOIN documentos d ON d.id = c.id_documento
                WHERE c.id_grupo = ?
                ORDER BY c.embedding <=> CAST(? AS vector)
                LIMIT ?
                """,
                (result, row) -> new RagDtos.SearchResult(
                        result.getString("id_documento"),
                        result.getString("original_filename"),
                        result.getInt("indice_fragmento"),
                        result.getString("texto"),
                        result.getDouble("distancia")),
                literal,
                grupoId,
                literal,
                topK);
    }

    private static void validateDimensions(List<Double> embedding) {
        if (embedding == null || embedding.size() != EMBEDDING_DIMENSIONS) {
            throw new IllegalStateException(
                    "La dimensión del embedding no coincide con el índice VECTOR(768).");
        }
    }

    private static String vectorLiteral(List<Double> vector) {
        return vector.stream()
                .map(Object::toString)
                .collect(Collectors.joining(",", "[", "]"));
    }
}
