package com.minerva.api.service;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertSame;

import java.util.List;

import org.junit.jupiter.api.Test;

import com.minerva.api.dto.RagDtos;

class RagKnowledgeServiceSanitizacionTest {

    @Test
    void eliminaCaracteresNulosDelTextoExtraido() {
        RagDtos.Chunk limpio = new RagDtos.Chunk(0, "Texto normal", List.of(0.1));
        RagDtos.Ingestion ingestion = new RagDtos.Ingestion("modelo", 20, List.of(
                limpio,
                new RagDtos.Chunk(1, "Uni\0dad 1\0", List.of(0.2))));

        RagDtos.Ingestion resultado = RagKnowledgeService.sinCaracteresNulos(ingestion);

        assertSame(limpio, resultado.chunks().get(0));
        assertEquals("Unidad 1", resultado.chunks().get(1).text());
        assertEquals(List.of(0.2), resultado.chunks().get(1).embedding());
        assertEquals("modelo", resultado.model());
    }
}
