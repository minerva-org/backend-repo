package com.minerva.api.service;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.HashSet;
import java.util.logging.Level;
import java.util.logging.Logger;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.minerva.api.dto.RagDtos;
import com.minerva.api.dto.SourceChunk;

import lombok.RequiredArgsConstructor;
import tools.jackson.databind.JsonNode;

/**
 * Reúne, por cada concepto del árbol, los fragmentos de las fuentes del grupo
 * que podrían contener su definición: primero coincidencias léxicas exactas
 * (definiciones antes que menciones) y, si no hay definición, vecinos vectoriales.
 */
@Service
@RequiredArgsConstructor
public class CurriculumEvidenceRetriever {
    private static final Logger LOGGER =
            Logger.getLogger(CurriculumEvidenceRetriever.class.getName());

    static final int MAX_CANDIDATES = 5;
    static final int MAX_LEXICAL_MENTIONS = 2;
    static final double MAX_VECTOR_DISTANCE = 0.55;
    static final String ORIGEN_DEFINICION = "LEXICA_DEFINICION";
    static final String ORIGEN_LEXICA = "LEXICA";
    static final String ORIGEN_VECTORIAL = "VECTORIAL";

    private final JdbcTemplate jdbcTemplate;
    private final GroupCurriculumEmbeddingService embeddingService;

    @Transactional
    public List<RagDtos.CurriculumMatch> retrieve(String grupoId, JsonNode tree) {
        long startedAt = System.nanoTime();
        List<CurriculumConceptRef> concepts = CurriculumConceptRef.collect(tree);
        if (concepts.isEmpty()) {
            LOGGER.log(Level.INFO,
                    "RECUPERACION_SIN_CONCEPTOS: grupoId={0}", grupoId);
            return List.of();
        }
        List<SourceChunk> chunks = loadChunks(grupoId);
        if (chunks.isEmpty()) {
            LOGGER.log(Level.WARNING,
                    "RECUPERACION_SIN_FRAGMENTOS: grupoId={0}, conceptos={1}",
                    new Object[]{grupoId, concepts.size()});
            return List.of();
        }

        List<LexicalEvidenceFinder.IndexedChunk> indexed =
                chunks.stream().map(LexicalEvidenceFinder.IndexedChunk::of).toList();
        Map<String, List<LexicalEvidenceFinder.Hit>> lexicalByConcept =
                new LinkedHashMap<>();
        List<CurriculumConceptRef> needVector = new ArrayList<>();
        for (CurriculumConceptRef concept : concepts) {
            List<LexicalEvidenceFinder.Hit> hits =
                    LexicalEvidenceFinder.find(indexed, concept.nombre());
            lexicalByConcept.put(concept.id(), hits);
            if (hits.stream().noneMatch(LexicalEvidenceFinder.Hit::definition)) {
                needVector.add(concept);
            }
        }
        Map<String, String> hashes = embeddingService.ensure(grupoId, needVector);

        Map<String, Map<Integer, SourceChunk>> byDocument = indexByDocument(chunks);
        List<RagDtos.CurriculumMatch> matches = new ArrayList<>();
        int withDefinition = 0;
        int withoutCandidates = 0;
        for (CurriculumConceptRef concept : concepts) {
            List<RagDtos.CurriculumMatch> candidates = candidatesFor(
                    grupoId, concept, lexicalByConcept.get(concept.id()),
                    hashes.get(concept.id()), byDocument);
            if (candidates.isEmpty()) {
                withoutCandidates++;
            } else if (ORIGEN_DEFINICION.equals(candidates.getFirst().origen())) {
                withDefinition++;
            }
            matches.addAll(candidates);
        }
        LOGGER.log(Level.INFO,
                "RECUPERACION_COMPLETADA: grupoId={0}, conceptos={1}, fragmentos={2}, conDefinicionLexica={3}, sinCandidatos={4}, candidatos={5}, duracionMs={6}",
                new Object[]{grupoId, concepts.size(), chunks.size(),
                        withDefinition, withoutCandidates, matches.size(),
                        (System.nanoTime() - startedAt) / 1_000_000});
        return List.copyOf(matches);
    }

    private List<RagDtos.CurriculumMatch> candidatesFor(
            String grupoId,
            CurriculumConceptRef concept,
            List<LexicalEvidenceFinder.Hit> hits,
            String hash,
            Map<String, Map<Integer, SourceChunk>> byDocument) {
        List<RagDtos.CurriculumMatch> candidates = new ArrayList<>();
        Set<String> seen = new HashSet<>();
        List<LexicalEvidenceFinder.Hit> definitions =
                hits.stream().filter(LexicalEvidenceFinder.Hit::definition).toList();
        int vectorCount = 0;

        if (!definitions.isEmpty()) {
            for (LexicalEvidenceFinder.Hit hit : definitions) {
                if (candidates.size() >= MAX_CANDIDATES) break;
                add(candidates, seen, concept, hit.chunk(), 0.0,
                        ORIGEN_DEFINICION, byDocument);
            }
        } else {
            for (LexicalEvidenceFinder.Hit hit : hits) {
                if (candidates.size() >= MAX_LEXICAL_MENTIONS) break;
                add(candidates, seen, concept, hit.chunk(), 0.0,
                        ORIGEN_LEXICA, byDocument);
            }
            for (VectorHit hit : vectorNeighbors(grupoId, hash)) {
                if (candidates.size() >= MAX_CANDIDATES) break;
                if (hit.distance() > MAX_VECTOR_DISTANCE) continue;
                if (add(candidates, seen, concept, hit.chunk(), hit.distance(),
                        ORIGEN_VECTORIAL, byDocument)) {
                    vectorCount++;
                }
            }
        }
        LOGGER.log(Level.INFO,
                "RECUPERACION_CONCEPTO: conceptoId={0}, nombre={1}, aciertosLexicos={2}, definiciones={3}, vectoriales={4}, candidatos={5}",
                new Object[]{concept.id(), concept.nombre(), hits.size(),
                        definitions.size(), vectorCount, candidates.size()});
        return candidates;
    }

    private boolean add(
            List<RagDtos.CurriculumMatch> candidates,
            Set<String> seen,
            CurriculumConceptRef concept,
            SourceChunk chunk,
            double distance,
            String origin,
            Map<String, Map<Integer, SourceChunk>> byDocument) {
        if (!seen.add(chunk.documentoId() + "#" + chunk.indice())) {
            return false;
        }
        Map<Integer, SourceChunk> document = byDocument.get(chunk.documentoId());
        SourceChunk previous = document.get(chunk.indice() - 1);
        SourceChunk next = document.get(chunk.indice() + 1);
        candidates.add(new RagDtos.CurriculumMatch(
                concept.id(),
                chunk.documentoId(),
                chunk.documentoNombre(),
                chunk.indice(),
                chunk.texto(),
                previous == null ? "" : previous.texto(),
                next == null ? "" : next.texto(),
                distance,
                origin));
        return true;
    }

    private record VectorHit(SourceChunk chunk, double distance) {
    }

    private List<VectorHit> vectorNeighbors(String grupoId, String hash) {
        if (hash == null) {
            return List.of();
        }
        return jdbcTemplate.query(
                """
                SELECT cg.id_documento, d.original_filename, cg.indice_fragmento,
                       cg.texto, cg.embedding <=> cc.embedding AS distancia
                FROM conocimiento_curriculo_grupo cc
                JOIN conocimiento_grupo cg ON cg.id_grupo = cc.id_grupo
                JOIN documentos d ON d.id = cg.id_documento
                WHERE cc.id_grupo = ? AND cc.hash_texto = ?
                ORDER BY cg.embedding <=> cc.embedding
                LIMIT ?
                """,
                (result, row) -> new VectorHit(
                        new SourceChunk(
                                result.getString("id_documento"),
                                result.getString("original_filename"),
                                result.getInt("indice_fragmento"),
                                result.getString("texto")),
                        result.getDouble("distancia")),
                grupoId,
                hash,
                MAX_CANDIDATES);
    }

    private List<SourceChunk> loadChunks(String grupoId) {
        return jdbcTemplate.query(
                """
                SELECT cg.id_documento, d.original_filename,
                       cg.indice_fragmento, cg.texto
                FROM conocimiento_grupo cg
                JOIN documentos d ON d.id = cg.id_documento
                WHERE cg.id_grupo = ?
                ORDER BY cg.id_documento, cg.indice_fragmento
                """,
                (result, row) -> new SourceChunk(
                        result.getString("id_documento"),
                        result.getString("original_filename"),
                        result.getInt("indice_fragmento"),
                        result.getString("texto")),
                grupoId);
    }

    private static Map<String, Map<Integer, SourceChunk>> indexByDocument(
            List<SourceChunk> chunks) {
        Map<String, Map<Integer, SourceChunk>> byDocument = new HashMap<>();
        for (SourceChunk chunk : chunks) {
            byDocument.computeIfAbsent(chunk.documentoId(), id -> new HashMap<>())
                    .put(chunk.indice(), chunk);
        }
        return byDocument;
    }
}
