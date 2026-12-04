package com.minerva.api.service;

import static com.minerva.api.service.HashSupport.sha256Hex;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.logging.Level;
import java.util.logging.Logger;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.minerva.api.dto.RagDtos;
import com.minerva.api.externalService.VectorSupport;

import lombok.RequiredArgsConstructor;

/**
 * Mantiene los embeddings del currículo de cada grupo. Se identifican por el
 * hash del texto del concepto (no por su id) para que funcionen con conceptos
 * sin guardar, renombrados o de grupos creados antes de existir esta tabla.
 */
@Service
@RequiredArgsConstructor
public class GroupCurriculumEmbeddingService {
    private static final Logger LOGGER =
            Logger.getLogger(GroupCurriculumEmbeddingService.class.getName());
    static final int EMBEDDING_BATCH_SIZE = 32;

    private final AiServiceClient aiServiceClient;
    private final JdbcTemplate jdbcTemplate;

    /** Asegura el embedding de cada concepto y devuelve idConcepto -> hash. */
    @Transactional
    public Map<String, String> ensure(
            String grupoId,
            List<CurriculumConceptRef> concepts) {
        long startedAt = System.nanoTime();
        Map<String, String> hashByConcept = new LinkedHashMap<>();
        Map<String, String> textByHash = new LinkedHashMap<>();
        for (CurriculumConceptRef concept : concepts) {
            String hash = sha256Hex(concept.ruta());
            hashByConcept.put(concept.id(), hash);
            textByHash.putIfAbsent(hash, concept.ruta());
        }
        if (textByHash.isEmpty()) {
            return hashByConcept;
        }

        Set<String> existing = new LinkedHashSet<>(jdbcTemplate.queryForList(
                "SELECT hash_texto FROM conocimiento_curriculo_grupo WHERE id_grupo = ?",
                String.class,
                grupoId));
        List<String> missing = new ArrayList<>();
        for (String hash : textByHash.keySet()) {
            if (!existing.contains(hash)) {
                missing.add(hash);
            }
        }

        for (int from = 0; from < missing.size(); from += EMBEDDING_BATCH_SIZE) {
            List<String> batch = missing.subList(
                    from, Math.min(from + EMBEDDING_BATCH_SIZE, missing.size()));
            RagDtos.Embedding response = aiServiceClient.embed(
                    batch.stream().map(textByHash::get).toList());
            for (int index = 0; index < batch.size(); index++) {
                List<Double> embedding = response.embeddings().get(index);
                VectorSupport.validateDimensions(embedding);
                jdbcTemplate.update(
                        """
                        INSERT INTO conocimiento_curriculo_grupo (
                            id_grupo, hash_texto, texto, embedding, modelo_embedding
                        ) VALUES (?, ?, ?, CAST(? AS vector), ?)
                        ON CONFLICT (id_grupo, hash_texto) DO NOTHING
                        """,
                        grupoId,
                        batch.get(index),
                        textByHash.get(batch.get(index)),
                        VectorSupport.literal(embedding),
                        response.model());
            }
        }

        LOGGER.log(Level.INFO,
                "EMBEDDINGS_CURRICULO_GRUPO: grupoId={0}, conceptos={1}, textosUnicos={2}, reutilizados={3}, nuevos={4}, duracionMs={5}",
                new Object[]{grupoId, concepts.size(), textByHash.size(),
                        textByHash.size() - missing.size(), missing.size(),
                        (System.nanoTime() - startedAt) / 1_000_000});
        return hashByConcept;
    }
}
