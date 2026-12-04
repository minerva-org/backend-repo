package com.minerva.api.dto;

import java.util.List;

import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

@Data
@Builder
@AllArgsConstructor
@NoArgsConstructor
public class GrupoDTO {
    private String id;
    private String claveGrupo;
    private String nombre;
    private String periodoId;
    private String periodoDescripcion;
    private String periodoCurso;
    private Boolean activo;
    private String docenteId;
    private Long plantelId;
    private String materiaId;
    private String materiaNombre;
    private List<String> alumnosIds;
    private String docenteNombre;
    private String docenteEmail;
}