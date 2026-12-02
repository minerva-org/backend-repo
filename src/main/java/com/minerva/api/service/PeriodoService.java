package com.minerva.api.service;

import java.util.List;

import com.minerva.api.dto.PeriodoDTO;
import com.minerva.api.dto.PeriodoRequestDTO;

public interface PeriodoService {
    List<PeriodoDTO> findAll();

    PeriodoDTO nuevoPeriodo(PeriodoRequestDTO request);

}
