package com.minerva.api.service;

import java.util.List;
import java.util.stream.Collectors;

final class VectorSupport {
    static final int EMBEDDING_DIMENSIONS = 768;

    private VectorSupport() {
    }

    static void validateDimensions(List<Double> embedding) {
        if (embedding == null || embedding.size() != EMBEDDING_DIMENSIONS) {
            throw new IllegalStateException(
                    "La dimensión del embedding no coincide con el índice VECTOR(768).");
        }
    }

    static String literal(List<Double> vector) {
        return vector.stream()
                .map(Object::toString)
                .collect(Collectors.joining(",", "[", "]"));
    }
}
