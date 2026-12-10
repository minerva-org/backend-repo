package com.minerva.api.service;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.stream.IntStream;

import org.junit.jupiter.api.Test;

import com.minerva.api.model.Pregunta;
import com.minerva.api.model.QuizXPregunta;

class IntentoServiceOrdenTest {

    private static List<QuizXPregunta> filas(int cantidad) {
        return IntStream.rangeClosed(1, cantidad).mapToObj(i -> {
            Pregunta pregunta = new Pregunta();
            pregunta.setId("p" + i);
            QuizXPregunta fila = new QuizXPregunta();
            fila.setPregunta(pregunta);
            return fila;
        }).toList();
    }

    private static List<String> ids(String intentoId, List<QuizXPregunta> filas) {
        return IntentoService.ordenDelIntento(intentoId, filas).stream().map(Pregunta::getId).toList();
    }

    @Test
    void mismoIntentoConservaElOrdenAlReanudar() {
        List<QuizXPregunta> filas = filas(10);
        assertEquals(ids("intento-1", filas), ids("intento-1", filas));
    }

    @Test
    void contieneTodasLasPreguntasSinRepetir() {
        List<String> orden = ids("intento-1", filas(10));
        assertEquals(10, orden.size());
        assertEquals(10, new HashSet<>(orden).size());
    }

    @Test
    void intentosDistintosRecibenOrdenesDistintos() {
        List<QuizXPregunta> filas = filas(10);
        List<String> original = filas.stream().map(f -> f.getPregunta().getId()).toList();
        Set<List<String>> ordenes = new HashSet<>();
        for (int i = 0; i < 20; i++) {
            ordenes.add(ids("intento-" + i, filas));
        }
        assertTrue(ordenes.size() > 15, "los alumnos deberían ver órdenes variados");
        assertTrue(ordenes.stream().anyMatch(orden -> !orden.equals(original)));
    }
}
