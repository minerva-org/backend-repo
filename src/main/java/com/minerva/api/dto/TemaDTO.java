package com.minerva.api.dto;

import java.util.List;

import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

@Data 
@Builder 
@NoArgsConstructor 
@AllArgsConstructor 
public class TemaDTO {
    private String id;
    private String nombre;

    /** Número de unidad o tema dentro de su contenedor (1, 2, 3...). */
    private Integer numero;
    private String unidadId;
    private List<ConceptoDTO> conceptos;
}
