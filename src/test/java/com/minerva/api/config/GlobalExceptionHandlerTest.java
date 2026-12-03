package com.minerva.api.config;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import org.junit.jupiter.api.Test;
import org.springframework.web.multipart.MaxUploadSizeExceededException;

class GlobalExceptionHandlerTest {

    // Input: archivo que excede el límite de Spring (10 MB).
    // Resultado esperado: 413 con un mensaje que indica el límite y qué hacer.
    @Test
    void explainsTheLimitWhenAnUploadIsTooLarge() {
        var response = new GlobalExceptionHandler()
                .handleUploadTooLarge(new MaxUploadSizeExceededException(10L * 1024 * 1024));

        assertEquals(413, response.getStatusCode().value());
        assertEquals("ARCHIVO_DEMASIADO_GRANDE", response.getBody().get("codigo"));
        assertTrue(response.getBody().get("mensaje").contains("10 MB"));
        assertTrue(response.getBody().get("mensaje").contains("divídelo"));
    }

    // Si Spring no informa el límite, el mensaje sigue siendo comprensible.
    @Test
    void staysReadableWhenTheLimitIsUnknown() {
        var response = new GlobalExceptionHandler()
                .handleUploadTooLarge(new MaxUploadSizeExceededException(-1));

        assertEquals(413, response.getStatusCode().value());
        assertTrue(response.getBody().get("mensaje").contains("tamaño máximo"));
    }

    // Input: el índice único de plan de estudio por materia se viola (carrera de dos solicitudes).
    // Resultado esperado: 409 con explicación y no el genérico "violación de integridad".
    @Test
    void explainsWhenTheSameFileIsAssignedToTwoMaterias() {
        var cause = new RuntimeException(
                "duplicate key value violates unique constraint \"uq_materia_documento_materia\"");
        var response = new GlobalExceptionHandler().handleDataIntegrityViolation(
                new org.springframework.dao.DataIntegrityViolationException("x", cause));

        assertEquals(409, response.getStatusCode().value());
        assertEquals("DOCUMENTO_YA_ASIGNADO", response.getBody().get("codigo"));
        assertTrue(response.getBody().get("mensaje").contains("dos materias"));
    }

    // Cualquier otra violación debe seguir dando un texto entendible en "mensaje".
    @Test
    void givesAReadableMessageForOtherIntegrityViolations() {
        var response = new GlobalExceptionHandler().handleDataIntegrityViolation(
                new org.springframework.dao.DataIntegrityViolationException(
                        "x", new RuntimeException("otra restricción")));

        assertEquals(400, response.getStatusCode().value());
        assertTrue(response.getBody().get("mensaje").contains("conflicto"));
    }
}
