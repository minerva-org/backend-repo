package com.minerva.api.service;

import java.time.LocalDate;
import java.time.ZoneId;
import java.util.List;
import java.util.Set;

import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import com.minerva.api.dto.PeriodoDTO;
import com.minerva.api.dto.PeriodoRequestDTO;
import com.minerva.api.mapper.Mapper;
import com.minerva.api.model.Periodo;
import com.minerva.api.repository.ConfiguracionRepository;
import com.minerva.api.repository.GrupoRepository;
import com.minerva.api.repository.PeriodoRepository;

import jakarta.persistence.EntityNotFoundException;
import lombok.RequiredArgsConstructor;

@Service
@RequiredArgsConstructor
public class PeriodoServiceImpl implements PeriodoService {

    private final PeriodoRepository periodoRepository;
    private final ConfiguracionRepository configuracionRepository;
    private final GrupoRepository grupoRepository;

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
        validarFechasSemestre(request.descripcion(), request.fechaInicio(), request.fechaFin());

        Periodo nuevoPeriodo = new Periodo();

        nuevoPeriodo.setDescripcion(request.descripcion());
        nuevoPeriodo.setCurso(request.curso());
        nuevoPeriodo.setFechaInicio(request.fechaInicio());
        nuevoPeriodo.setFechaFin(request.fechaFin());

        Periodo periodoGuardado = periodoRepository.save(nuevoPeriodo);

        return Mapper.toDTO(periodoGuardado);
    }

    private void validarFechasSemestre(String descripcion, LocalDate fechaInicio, LocalDate fechaFin) {
        int mesInicio = fechaInicio.getMonthValue();
        int mesFin = fechaFin.getMonthValue();

        if ("ENE-JUN".equals(descripcion)) {
            if (mesInicio < 1 || mesInicio > 6 ||
                    mesFin < 1 || mesFin > 6) {
                throw new ResponseStatusException(
                        HttpStatus.BAD_REQUEST,
                        "Las fechas deben corresponder al semestre ENE-JUN.");
            }

        } else if ("AGO-DIC".equals(descripcion)) {
            if (mesInicio < 8 || mesInicio > 12 ||
                    mesFin < 8 || mesFin > 12) {
                throw new ResponseStatusException(
                        HttpStatus.BAD_REQUEST,
                        "Las fechas deben corresponder al semestre AGO-DIC.");
            }
        }
    }

    @Override
    public PeriodoDTO actualizarFechasPeriodo(
            String id,
            LocalDate fechaInicio,
            LocalDate fechaFin) {

        Periodo periodo = periodoRepository.findById(id)
                .orElseThrow(() -> new EntityNotFoundException(
                        "No se encontró el periodo con id: " + id));

        LocalDate hoy = LocalDate.now(ZoneId.of("America/Mazatlan"));

        if (periodo.getFechaInicio() == null || !hoy.isBefore(periodo.getFechaInicio())) {
            throw new IllegalStateException(
                    "No se puede actualizar un periodo que ya ha iniciado");
        }

        if (fechaInicio == null || fechaFin == null) {
            throw new IllegalArgumentException(
                    "Las fechas de inicio y fin son obligatorias.");
        }

        if (!fechaInicio.isBefore(fechaFin)) {
            throw new IllegalArgumentException(
                    "La fecha de finalización debe ser posterior a la fecha de inicio.");
        }

        if (fechaInicio.isBefore(hoy) || fechaFin.isBefore(hoy)) {
            throw new IllegalArgumentException(
                    "Las fechas no pueden ser anteriores a la fecha actual.");
        }

        validarFechasSemestre(
                periodo.getDescripcion(),
                fechaInicio,
                fechaFin);

        if (periodoRepository
                .existsByIdNotAndFechaInicioLessThanEqualAndFechaFinGreaterThanEqual(
                        id, fechaFin, fechaInicio)) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT,
                    "Las fechas seleccionadas se traslapan con otro periodo.");
        }

        periodo.setFechaInicio(fechaInicio);
        periodo.setFechaFin(fechaFin);

        Periodo actualizado = periodoRepository.save(periodo);

        return Mapper.toDTO(actualizado);
    }

    @Override
    @Transactional
    public void eliminarPeriodo(String id) {
        Periodo periodo = periodoRepository.findById(id)
                .orElseThrow(() -> new EntityNotFoundException(
                        "No se encontró el periodo con id: " + id));

        LocalDate hoy = LocalDate.now(ZoneId.of("America/Mazatlan"));
        boolean esPeriodoActual = configuracionRepository.findById("PERIODO")
                .map(config -> id.equals(config.getValor()))
                .orElse(false);

        if (esPeriodoActual || periodo.getFechaInicio() == null || !hoy.isBefore(periodo.getFechaInicio())) {
            throw new IllegalStateException(
                    "Solo se puede eliminar un periodo que no ha sido activo previamente");
        }

        if (grupoRepository.existsByPeriodo_Id(id)) {
            throw new IllegalStateException(
                    "No se puede eliminar un periodo que tiene grupos asociados");
        }

        periodoRepository.delete(periodo);
    }
}