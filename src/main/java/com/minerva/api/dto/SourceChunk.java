package com.minerva.api.dto;

/** Fragmento de una fuente del grupo, con su contexto inmediato. */
public record SourceChunk(
        String documentoId,
        String documentoNombre,
        int indice,
        String texto) {
}
