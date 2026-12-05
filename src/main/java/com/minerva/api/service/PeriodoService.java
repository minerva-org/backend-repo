package com.minerva.api.service;

import java.time.LocalDate;
import java.util.List;

import com.minerva.api.dto.PeriodoDTO;
import com.minerva.api.dto.PeriodoRequestDTO;

public interface PeriodoService {
    List<PeriodoDTO> findAll();

    PeriodoDTO nuevoPeriodo(PeriodoRequestDTO request);

    PeriodoDTO actualizarFechasPeriodo(String id, LocalDate fechaInicio, LocalDate fechaFin);

    void eliminarPeriodo(String id);
}
