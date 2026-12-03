package com.minerva.api.repository;

import java.time.LocalDate;
import java.util.List;

import org.springframework.data.jpa.repository.JpaRepository;

import com.minerva.api.model.Periodo;

public interface PeriodoRepository extends JpaRepository<Periodo, String> {
    boolean existsByDescripcionAndCurso(String descripcion, String curso);

    boolean existsByFechaInicioLessThanEqualAndFechaFinGreaterThanEqual(LocalDate fechaFin, LocalDate fechaInicio);

    boolean existsByIdNotAndFechaInicioLessThanEqualAndFechaFinGreaterThanEqual(
            String id,
            LocalDate fechaFin,
            LocalDate fechaInicio);

    List<Periodo> findByFechaInicioLessThanEqualOrderByFechaInicioDesc(LocalDate fecha);
}
