package com.minerva.api.dto.EstadisticasDTO;

public record EstadisticasGrupoDTO(
                String grupoId,
                String nombreGrupo,
                String claveGrupo,
                String periodoId,
                String periodoDescripcion,
                String periodoCurso,
                double promedioGeneral,
                double porcentajeAprobacion,
                double porcentajeReprobacion,
                double indiceFocoLimpio,
                long alumnosEvaluados,
                long quizzesAplicados,
                long intentosFinalizados,
                long incidenciasFoco,
                long intentosAprobados,
                long intentosReprobados) {
}