package com.minerva.api.service;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.util.List;

import org.junit.jupiter.api.Test;

import com.minerva.api.dto.SourceChunk;
import com.minerva.api.service.LexicalEvidenceFinder.Hit;
import com.minerva.api.service.LexicalEvidenceFinder.IndexedChunk;

class LexicalEvidenceFinderTest {

    @Test
    void explicitDefinitionComesBeforeMentions() {
        List<Hit> hits = LexicalEvidenceFinder.find(indexed(
                "El Scrum Master es responsable de la efectividad.",
                "Scrum es un marco de trabajo liviano que ayuda a generar valor.",
                "Los equipos usan Scrum en proyectos complejos."), "Scrum");

        assertEquals(3, hits.size());
        assertTrue(hits.getFirst().definition());
        assertEquals(1, hits.getFirst().chunk().indice());
        assertFalse(hits.get(1).definition());
    }

    @Test
    void doesNotTreatRelatedConceptDefinitionAsDefinitionOfConcept() {
        List<Hit> hits = LexicalEvidenceFinder.find(indexed(
                "El Sprint Backlog se compone del Objetivo del Sprint y el plan."),
                "Scrum");

        assertTrue(hits.isEmpty());
    }

    @Test
    void ignoresCaseAccentsAndPunctuation() {
        List<Hit> hits = LexicalEvidenceFinder.find(indexed(
                "PLANEACIÓN: es el proceso de definir objetivos."), "Planeación");

        assertEquals(1, hits.size());
        assertTrue(hits.getFirst().definition());
    }

    @Test
    void detectsIntroducedDefinitions() {
        List<Hit> hits = LexicalEvidenceFinder.find(indexed(
                "Este conjunto se denomina Sprint Backlog."), "Sprint Backlog");

        assertTrue(hits.getFirst().definition());
    }

    @Test
    void matchesWholeWordsOnly() {
        List<Hit> hits = LexicalEvidenceFinder.find(indexed(
                "El escrumbado no es una palabra relacionada."), "Scrum");

        assertTrue(hits.isEmpty());
    }

    @Test
    void ordersDefinitionsByDocumentPositionRegardlessOfRepetitions() {
        List<Hit> hits = LexicalEvidenceFinder.find(indexed(
                "Intro. Scrum es un marco de trabajo liviano.",
                "Scrum es esto y Scrum es aquello; Scrum es tambien lo otro."),
                "Scrum");

        assertEquals(0, hits.getFirst().chunk().indice());
        assertEquals(1, hits.get(1).chunk().indice());
    }

    @Test
    void ranksMentionsByOccurrencesWhenNoDefinition() {
        List<Hit> hits = LexicalEvidenceFinder.find(indexed(
                "Se usa Scrum una vez.",
                "Scrum aparece y Scrum se repite con Scrum otra vez."), "Scrum");

        assertEquals(1, hits.getFirst().chunk().indice());
        assertEquals(3, hits.getFirst().occurrences());
    }

    @Test
    void searchNameDropsParenthesesAndLists() {
        assertEquals("estructuras selectivas",
                LexicalEvidenceFinder.searchName(
                        "Estructuras selectivas (simple, doble y múltiple)"));
        assertEquals("scrum", LexicalEvidenceFinder.searchName("Scrum, roles"));
        assertEquals("", LexicalEvidenceFinder.searchName(null));
    }

    @Test
    void returnsNothingForVeryShortOrBlankNames() {
        List<IndexedChunk> chunks = indexed("La IA es una disciplina.");

        assertTrue(LexicalEvidenceFinder.find(chunks, "IA").isEmpty());
        assertTrue(LexicalEvidenceFinder.find(chunks, "  ").isEmpty());
        assertTrue(LexicalEvidenceFinder.find(chunks, null).isEmpty());
    }

    @Test
    void returnsNothingWithoutChunksOrMatches() {
        assertTrue(LexicalEvidenceFinder.find(List.of(), "Scrum").isEmpty());
        assertTrue(LexicalEvidenceFinder.find(
                indexed("Texto sin relación alguna."), "Scrum").isEmpty());
    }

    private static List<IndexedChunk> indexed(String... texts) {
        return java.util.stream.IntStream.range(0, texts.length)
                .mapToObj(index -> IndexedChunk.of(
                        new SourceChunk("DOC-1", "guia.pdf", index, texts[index])))
                .toList();
    }
}
