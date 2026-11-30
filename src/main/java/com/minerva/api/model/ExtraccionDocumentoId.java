package com.minerva.api.model;

import java.io.Serializable;

import jakarta.persistence.Column;
import jakarta.persistence.Embeddable;
import lombok.EqualsAndHashCode;
import lombok.Getter;
import lombok.Setter;

@Getter
@Setter
@EqualsAndHashCode
@Embeddable
public class ExtraccionDocumentoId implements Serializable {
    @Column(name = "checksum_sha256", nullable = false, length = 64)
    private String checksumSha256;

    @Column(name = "tipo_proceso", nullable = false, length = 40)
    private String tipoProceso;

    @Column(name = "prompt_version", nullable = false, length = 40)
    private String promptVersion;
}
