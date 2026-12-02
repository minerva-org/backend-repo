package com.minerva.api.dto;

import java.time.Instant;
import java.time.LocalDate;

public record PeriodoDTO(String id, String descripcion, String curso, LocalDate fechaInicio, LocalDate fechaFin,
        Instant fechaCreacion) {

}
