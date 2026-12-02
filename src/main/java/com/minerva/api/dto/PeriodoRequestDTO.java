package com.minerva.api.dto;

import java.time.LocalDate;

public record PeriodoRequestDTO(String descripcion, String curso, LocalDate fechaInicio, LocalDate fechaFin) {

}
