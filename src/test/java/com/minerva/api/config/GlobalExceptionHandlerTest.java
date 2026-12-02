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
}
