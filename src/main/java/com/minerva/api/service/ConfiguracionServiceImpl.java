package com.minerva.api.service;

import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.List;

import org.springframework.transaction.annotation.Transactional;
import org.springframework.stereotype.Service;

import com.minerva.api.dto.ConfiguracionDTO;
import com.minerva.api.mapper.Mapper;
import com.minerva.api.model.Configuracion;
import com.minerva.api.model.Periodo;
import com.minerva.api.repository.ConfiguracionRepository;
import com.minerva.api.repository.PeriodoRepository;

import jakarta.persistence.EntityNotFoundException;
import lombok.RequiredArgsConstructor;

@Service
@RequiredArgsConstructor
public class ConfiguracionServiceImpl implements ConfiguracionService {

    private final ConfiguracionRepository configuracionRepository;
    private final PeriodoRepository periodoRepository;
    private final GrupoService grupoService;

    @Override
    public ConfiguracionDTO saveConfiguracion(Configuracion configuracion) {
        Configuracion config = configuracionRepository.findById(configuracion.getId())
                .orElseThrow(() -> new EntityNotFoundException(
                        "No se encontró la configuracion con la siguiente ID: " + configuracion.getId()));

        config.setDescripcion(configuracion.getDescripcion());
        config.setValor(configuracion.getValor());
        config.setFechaActualizacion(configuracion.getFechaActualizacion());

        return Mapper.toDTO(config);
    }

    @Override
    public List<ConfiguracionDTO> findAll() {
        return configuracionRepository.findAll()
                .stream()
                .map(Mapper::toDTO)
                .toList();
    }

    @Override
    public ConfiguracionDTO findConfiguracionById(String configId) {
        Configuracion config = configuracionRepository.findById(configId)
                .orElseThrow(() -> new EntityNotFoundException(
                        "No se encontró la configuración con el siguiente ID: " + configId));

        return Mapper.toDTO(config);
    }

    @Override
    @Transactional
    public ConfiguracionDTO cambiarPeriodoActual(String periodoId) {

        if (periodoId == null || periodoId.isBlank()) {
            throw new IllegalArgumentException(
                    "El periodo es obligatorio para el cambio");
        }

        Configuracion configPeriodo = configuracionRepository.findById("PERIODO")
                .orElseThrow(() -> new EntityNotFoundException(
                        "No existe la configuración PERIODO"));

        String periodoAnteriorId = configPeriodo.getValor();

        if (periodoAnteriorId == null || periodoAnteriorId.isBlank()) {
            throw new IllegalStateException(
                    "No existe un periodo activo actualmente");
        }

        if (periodoId.equals(periodoAnteriorId)) {
            return Mapper.toDTO(configPeriodo);
        }

        Periodo periodoAnterior = periodoRepository.findById(periodoAnteriorId)
                .orElseThrow(() -> new EntityNotFoundException(
                        "No se encontró el periodo actual"));

        Periodo periodoNuevo = periodoRepository.findById(periodoId)
                .orElseThrow(() -> new EntityNotFoundException(
                        "No se encontró el periodo solicitado"));

        if (periodoAnterior.getFechaFin() == null) {
            throw new IllegalStateException(
                    "El periodo actual no tiene fecha de finalización configurada");
        }

        if (periodoNuevo.getFechaInicio() == null ||
                periodoNuevo.getFechaFin() == null) {
            throw new IllegalStateException(
                    "El siguiente periodo no tiene fechas configuradas");
        }

        if (!periodoNuevo.getFechaInicio().isBefore(periodoNuevo.getFechaFin())
                && !periodoNuevo.getFechaInicio().equals(periodoNuevo.getFechaFin())) {
            throw new IllegalStateException(
                    "Las fechas del periodo solicitado no son válidas");
        }

        LocalDate hoy = LocalDate.now(ZoneId.of("America/Mazatlan"));

        if (periodoNuevo.getFechaFin().isBefore(hoy)) {
            throw new IllegalStateException(
                    "No se puede activar un periodo que ya finalizó");
        }

        // Buscar el periodo inmediatamente posterior al actual.
        Periodo siguientePeriodo = periodoRepository.findAll()
                .stream()
                .filter(periodo -> periodo.getFechaInicio() != null)
                .filter(periodo -> periodo.getFechaFin() != null)
                .filter(periodo -> periodo.getFechaInicio().isAfter(periodoAnterior.getFechaFin()))
                .sorted((a, b) -> a.getFechaInicio().compareTo(b.getFechaInicio()))
                .findFirst()
                .orElseThrow(() -> new IllegalStateException(
                        "No existe un siguiente periodo académico configurado"));

        // Impedir saltar periodos.
        if (!siguientePeriodo.getId().equals(periodoNuevo.getId())) {
            throw new IllegalStateException(
                    "Solo puedes cambiar al siguiente periodo académico: "
                            + siguientePeriodo.getDescripcion() + " "
                            + siguientePeriodo.getCurso());
        }

        // Desactivar los grupos del periodo anterior.
        grupoService.desactivarGruposCambioPeriodo(periodoAnterior);

        configPeriodo.setDescripcion(
                periodoNuevo.getDescripcion() + " " + periodoNuevo.getCurso());

        configPeriodo.setValor(periodoNuevo.getId());
        configPeriodo.setFechaActualizacion(Instant.now());

        configuracionRepository.save(configPeriodo);

        return Mapper.toDTO(configPeriodo);
    }

    @Override
    public ConfiguracionDTO getConfiguracionById(String configuracionId) {
        if (configuracionId == null || configuracionId.isBlank()) {
            throw new IllegalArgumentException("El id es obligatorio");
        }

        Configuracion config = configuracionRepository.findById(configuracionId)
                .orElseThrow(() -> new EntityNotFoundException(
                        "No se encontró la configuración con el siguiente ID: " + configuracionId));

        return Mapper.toDTO(config);
    }

    @Override
    public ConfiguracionDTO desactivarPeriodoActual() {

        Configuracion configPeriodo = configuracionRepository.findById("PERIODO")
                .orElseThrow(() -> new EntityNotFoundException(
                        "Esa configuracion no ha sido agregada"));

        if (configPeriodo.getValor() == null ||
                configPeriodo.getValor().isBlank()) {
            throw new IllegalStateException("No hay un periodo activo para desactivar");
        }

        Periodo periodo = periodoRepository.findById(configPeriodo.getValor())
                .orElseThrow(() -> new EntityNotFoundException(
                        "No se encontró el periodo activo"));

        LocalDate hoy = LocalDate.now(ZoneId.of("America/Mazatlan"));

        if (hoy.isBefore(periodo.getFechaFin())) {
            throw new IllegalStateException(
                    "No se puede desactivar el periodo antes de su fecha de cierre");
        }

        configPeriodo.setValor("");
        configPeriodo.setDescripcion("Sin periodo activo");
        configPeriodo.setFechaActualizacion(Instant.now());

        configuracionRepository.save(configPeriodo);

        return Mapper.toDTO(configPeriodo);
    }

}
