package com.minerva.api.dto;

import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

@Data 
@Builder 
@AllArgsConstructor 
@NoArgsConstructor 
public class RespuestaRequestDTO {
        private String preguntaId;
        private String opcionId;
        /** Ya no se usa: el servidor registra los cambios de pantalla al momento. */
        private Integer cambiosPantalla;
    }
