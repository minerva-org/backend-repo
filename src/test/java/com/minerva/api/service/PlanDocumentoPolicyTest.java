package com.minerva.api.service;

import static org.junit.jupiter.api.Assertions.assertDoesNotThrow;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import java.util.Optional;

import org.junit.jupiter.api.Test;
import org.springframework.web.server.ResponseStatusException;

import com.minerva.api.model.Documento;
import com.minerva.api.model.Materia;
import com.minerva.api.repository.MateriaRepository;

class PlanDocumentoPolicyTest {
    private final MateriaRepository repository = mock(MateriaRepository.class);

    // Input: archivo que ya es el plan de otra materia.
    // Resultado esperado: 409 que nombra el archivo y la otra materia.
    @Test
    void rejectsAFileAlreadyAssignedToAnotherMateria() {
        Documento documento = mock(Documento.class);
        when(documento.getId()).thenReturn("DOC-1");
        when(documento.getOriginalFilename()).thenReturn("plan.pdf");
        Materia otra = mock(Materia.class);
        when(otra.getNombre()).thenReturn("Cálculo Integral");
        when(repository.findFirstByDocumentoMateria_IdAndIdNot("DOC-1", "MAT-2"))
                .thenReturn(Optional.of(otra));

        var error = assertThrows(ResponseStatusException.class,
                () -> PlanDocumentoPolicy.ensureAvailable(repository, documento, "MAT-2"));

        assertEquals(409, error.getStatusCode().value());
        assertTrue(error.getReason().contains("plan.pdf"));
        assertTrue(error.getReason().contains("Cálculo Integral"));
    }

    // La misma materia puede conservar o volver a subir su propio archivo.
    @Test
    void allowsTheFileWhenNoOtherMateriaUsesIt() {
        Documento documento = mock(Documento.class);
        when(documento.getId()).thenReturn("DOC-1");
        when(repository.findFirstByDocumentoMateria_IdAndIdNot("DOC-1", "MAT-1"))
                .thenReturn(Optional.empty());

        assertDoesNotThrow(
                () -> PlanDocumentoPolicy.ensureAvailable(repository, documento, "MAT-1"));
        assertDoesNotThrow(
                () -> PlanDocumentoPolicy.ensureAvailable(repository, null, "MAT-1"));
    }
}
