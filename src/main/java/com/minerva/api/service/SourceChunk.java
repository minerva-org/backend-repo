package com.minerva.api.service;

/** Fragmento de una fuente del grupo, con su contexto inmediato. */
record SourceChunk(
        String documentoId,
        String documentoNombre,
        int indice,
        String texto) {
}
