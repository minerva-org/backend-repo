package com.minerva.api.service;

import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

import com.minerva.api.model.Documento;
import com.minerva.api.model.Materia;
import com.minerva.api.repository.MateriaRepository;

/**
 * Un archivo (identificado por su SHA-256) solo puede ser el plan de estudio de
 * una materia: la base lo exige con un índice único. Se valida antes de guardar
 * para explicar el motivo en lugar de fallar con un error de integridad.
 */
public final class PlanDocumentoPolicy {
    static final String MENSAJE_SIN_NOMBRE_MATERIA = "otra materia";

    private PlanDocumentoPolicy() {
    }

    static void ensureAvailable(
            MateriaRepository materiaRepository,
            Documento documento,
            String materiaId) {
        if (documento == null) {
            return;
        }
        materiaRepository
                .findFirstByDocumentoMateria_IdAndIdNot(
                        documento.getId(), materiaId == null ? "" : materiaId)
                .ifPresent(owner -> {
                    throw alreadyAssigned(documento, owner);
                });
    }

    static ResponseStatusException alreadyAssigned(Documento documento, Materia owner) {
        return new ResponseStatusException(HttpStatus.CONFLICT, message(
                documento == null ? null : documento.getOriginalFilename(),
                owner == null ? null : owner.getNombre()));
    }

    /** Mensaje común para la validación previa y para la violación del índice único. */
    public static String message(String filename, String materiaNombre) {
        String archivo = filename == null || filename.isBlank()
                ? "Este archivo"
                : "El archivo \"" + filename + "\"";
        String materia = materiaNombre == null || materiaNombre.isBlank()
                ? MENSAJE_SIN_NOMBRE_MATERIA
                : "la materia \"" + materiaNombre + "\"";
        return archivo + " ya es el plan de estudio de " + materia
                + ", y un mismo archivo no puede usarse en dos materias. "
                + "Sube otro archivo o, si es la misma materia, usa la que ya existe.";
    }
}
