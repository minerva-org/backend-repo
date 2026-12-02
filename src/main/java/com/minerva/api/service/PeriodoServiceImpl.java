package com.minerva.api.service;

import java.util.List;
import java.util.Set;

import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.web.server.ResponseStatusException;

import com.minerva.api.dto.PeriodoDTO;
import com.minerva.api.dto.PeriodoRequestDTO;
import com.minerva.api.mapper.Mapper;
import com.minerva.api.model.Periodo;
import com.minerva.api.repository.PeriodoRepository;

import lombok.RequiredArgsConstructor;

@Service
@RequiredArgsConstructor
public class PeriodoServiceImpl implements PeriodoService {

    private final PeriodoRepository periodoRepository;

    private static final Set<String> SEMESTRES_VALIDOS = Set.of("ENE-JUN", "AGO-DIC");

    @Override
    public List<PeriodoDTO> findAll() {
        return periodoRepository.findAll()
                .stream()
                .map(Mapper::toDTO)
                .toList();
    }

    @Override
    public PeriodoDTO nuevoPeriodo(PeriodoRequestDTO request) {

        // Validar semestre
        if (request.descripcion() == null ||
                !SEMESTRES_VALIDOS.contains(request.descripcion())) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "El semestre debe ser ENE-JUN o AGO-DIC.");
        }

        if (request.curso() == null || !request.curso().matches("\\d{4}")) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "El año del curso debe tener cuatro dígitos.");
        }

        if (request.fechaInicio() == null || request.fechaFin() == null) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "Las fechas de inicio y fin son obligatorias.");
        }

        if (!request.fechaFin().isAfter(request.fechaInicio())) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "La fecha de finalización debe ser posterior a la fecha de inicio.");
        }

        if (periodoRepository.existsByDescripcionAndCurso(
                request.descripcion(), request.curso())) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT,
                    "Ya existe un periodo para ese semestre y año.");
        }

        if (periodoRepository.existsByFechaInicioLessThanEqualAndFechaFinGreaterThanEqual(
                request.fechaFin(), request.fechaInicio())) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT,
                    "Las fechas seleccionadas se traslapan con otro periodo.");
        }
        validarFechasSemestre(request);

        Periodo nuevoPeriodo = new Periodo();

        nuevoPeriodo.setDescripcion(request.descripcion());
        nuevoPeriodo.setCurso(request.curso());
        nuevoPeriodo.setFechaInicio(request.fechaInicio());
        nuevoPeriodo.setFechaFin(request.fechaFin());

        Periodo periodoGuardado = periodoRepository.save(nuevoPeriodo);

        return Mapper.toDTO(periodoGuardado);
    }

    private void validarFechasSemestre(PeriodoRequestDTO request) {
        int mesInicio = request.fechaInicio().getMonthValue();
        int mesFin = request.fechaFin().getMonthValue();

        if ("ENE-JUN".equals(request.descripcion())) {
            if (mesInicio < 1 || mesInicio > 6 ||
                    mesFin < 1 || mesFin > 6) {
                throw new ResponseStatusException(
                        HttpStatus.BAD_REQUEST,
                        "Las fechas deben corresponder al semestre ENE-JUN.");
            }
        } else if ("AGO-DIC".equals(request.descripcion())) {
            if (mesInicio < 8 || mesInicio > 12 ||
                    mesFin < 8 || mesFin > 12) {
                throw new ResponseStatusException(
                        HttpStatus.BAD_REQUEST,
                        "Las fechas deben corresponder al semestre AGO-DIC.");
            }
        }
    }
}