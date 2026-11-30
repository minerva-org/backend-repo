package com.minerva.api.model;

import java.time.Instant;

import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.EmbeddedId;
import jakarta.persistence.Table;
import lombok.Getter;
import lombok.Setter;

@Getter
@Setter
@Entity
@Table(name = "extraccion_documento")
public class ExtraccionDocumento {
    @EmbeddedId
    private ExtraccionDocumentoId id;

    @Column(name = "modelo", length = 100)
    private String modelo;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "resultado_json", nullable = false, columnDefinition = "jsonb")
    private String resultadoJson;

    @Column(name = "caracter_count", nullable = false)
    private int caracterCount;

    @Column(name = "creado_en", nullable = false, updatable = false)
    private Instant creadoEn;

    @Column(name = "actualizado_en", nullable = false)
    private Instant actualizadoEn;
}
