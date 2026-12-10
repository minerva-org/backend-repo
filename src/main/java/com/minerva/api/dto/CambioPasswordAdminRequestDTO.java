package com.minerva.api.dto;

import lombok.Data;

/** Contraseña nueva que un administrador asigna a otra persona. */
@Data
public class CambioPasswordAdminRequestDTO {
    private String password;
}
