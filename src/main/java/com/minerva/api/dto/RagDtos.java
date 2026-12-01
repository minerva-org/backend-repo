package com.minerva.api.dto;

import java.util.List;

public final class RagDtos {
    private RagDtos() {
    }

    public record Ingestion(String model, int characterCount, List<Chunk> chunks) {
    }

    public record Chunk(int index, String text, List<Double> embedding) {
    }

    public record Embedding(String model, List<List<Double>> embeddings) {
    }

    public record SearchResult(
            String documentoId,
            String documentoNombre,
            int indiceFragmento,
            String texto,
            double distancia) {
    }

    public record CurriculumMatch(
            String nodoId,
            String documentoId,
            String documentoNombre,
            int indiceFragmento,
            String texto,
            String textoAnterior,
            String textoPosterior,
            double distancia,
            String origen) {
    }
}
