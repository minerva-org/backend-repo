package com.minerva.api.service;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.anyList;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.jdbc.core.JdbcTemplate;

import com.minerva.api.dto.RagDtos;
import com.minerva.api.externalService.VectorSupport;

class GroupCurriculumEmbeddingServiceTest {
    private AiServiceClient aiClient;
    private JdbcTemplate jdbc;
    private GroupCurriculumEmbeddingService service;

    @BeforeEach
    void setUp() {
        aiClient = mock(AiServiceClient.class);
        jdbc = mock(JdbcTemplate.class);
        service = new GroupCurriculumEmbeddingService(aiClient, jdbc);
        when(jdbc.queryForList(anyString(), eq(String.class), anyString()))
                .thenReturn(List.of());
        when(aiClient.embed(anyList())).thenAnswer(invocation -> {
            List<String> texts = invocation.getArgument(0);
            return new RagDtos.Embedding("embeddinggemma",
                    texts.stream().map(text -> vector()).toList());
        });
    }

    @Test
    void embedsNewConceptsAndReturnsHashPerConcept() {
        Map<String, String> hashes = service.ensure("G1", List.of(
                concept("C1", "Unidad: A / Concepto: Scrum"),
                concept("TEMP-1", "Unidad: A / Concepto: Kanban")));

        assertEquals(2, hashes.size());
        verify(jdbc, times(2)).update(anyString(),
                org.mockito.ArgumentMatchers.<Object>any(),
                org.mockito.ArgumentMatchers.<Object>any(),
                org.mockito.ArgumentMatchers.<Object>any(),
                org.mockito.ArgumentMatchers.<Object>any(),
                org.mockito.ArgumentMatchers.<Object>any());
    }

    @Test
    void reusesExistingEmbeddingsWithoutCallingAi() {
        String text = "Unidad: A / Concepto: Scrum";
        when(jdbc.queryForList(anyString(), eq(String.class), anyString()))
                .thenReturn(List.of(HashSupport.sha256Hex(text)));

        service.ensure("G1", List.of(concept("C1", text)));

        verify(aiClient, never()).embed(anyList());
    }

    @Test
    void embedsRepeatedTextOnlyOnce() {
        service.ensure("G1", List.of(
                concept("C1", "Mismo texto"), concept("C2", "Mismo texto")));

        ArgumentCaptor<List<String>> captor = ArgumentCaptor.forClass(List.class);
        verify(aiClient).embed(captor.capture());
        assertEquals(1, captor.getValue().size());
    }

    @Test
    void splitsLargeTreesIntoBatches() {
        List<CurriculumConceptRef> concepts = new ArrayList<>();
        for (int index = 0; index < 70; index++) {
            concepts.add(concept("C" + index, "Concepto " + index));
        }

        service.ensure("G1", concepts);

        verify(aiClient, times(3)).embed(anyList());
    }

    @Test
    void doesNothingForEmptyTree() {
        assertTrue(service.ensure("G1", List.of()).isEmpty());
        verify(aiClient, never()).embed(anyList());
    }

    @Test
    void rejectsEmbeddingsWithWrongDimensions() {
        when(aiClient.embed(anyList())).thenReturn(new RagDtos.Embedding(
                "m", List.of(List.of(0.1, 0.2))));

        assertThrows(IllegalStateException.class, () -> service.ensure(
                "G1", List.of(concept("C1", "Scrum"))));
    }

    @Test
    void propagatesAiServiceFailure() {
        when(aiClient.embed(anyList())).thenThrow(
                new AiServiceClient.AiServiceUnavailableException("caido"));

        assertThrows(AiServiceClient.AiServiceUnavailableException.class,
                () -> service.ensure("G1", List.of(concept("C1", "Scrum"))));
    }

    private static CurriculumConceptRef concept(String id, String route) {
        return new CurriculumConceptRef(id, route, route);
    }

    private static List<Double> vector() {
        return java.util.Collections.nCopies(VectorSupport.EMBEDDING_DIMENSIONS, 0.1);
    }
}
