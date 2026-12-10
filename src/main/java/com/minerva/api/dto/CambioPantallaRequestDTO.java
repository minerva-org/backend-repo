package com.minerva.api.dto;

import lombok.AllArgsConstructor;
import lombok.Data;
import lombok.NoArgsConstructor;

/** Pregunta que el alumno tenía en pantalla cuando salió de ella. */
@Data
@NoArgsConstructor
@AllArgsConstructor
public class CambioPantallaRequestDTO {
    private String preguntaId;
}
