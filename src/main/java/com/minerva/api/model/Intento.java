package com.minerva.api.model;

import java.time.Instant;
import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.FetchType;
import jakarta.persistence.Id;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.ManyToOne;
import jakarta.persistence.PrePersist;
import jakarta.persistence.Table;
import lombok.Getter;
import lombok.RequiredArgsConstructor;
import lombok.Setter;

@RequiredArgsConstructor 
@Getter 
@Setter 
@Entity 
@Table (name = "intentos")
public class Intento {
    @Id 
    @Column(name = "id")
    private String id;

    @JoinColumn (name = "id_quiz", nullable = true)
    @ManyToOne (fetch = FetchType.LAZY)
    private Quiz quiz;

    @JoinColumn (name = "id_alumno", nullable = true)
    @ManyToOne (fetch = FetchType.LAZY)
    private Alumno alumno;

    @Column (name = "fecha_inicio", updatable = false, nullable = false)
    private Instant fechaInicio;

    @Column (name = "fecha_envio")
    private Instant fechaEnvio;

    /** Cambios de pantalla de la pregunta actual (aún sin responder). */
    @Column (name = "cambios_pantalla_actual", nullable = false)
    private int cambiosPantallaActual;

    @PrePersist
    private void generarId() {
        if (id == null) id = UUID.randomUUID().toString();
    }
}
