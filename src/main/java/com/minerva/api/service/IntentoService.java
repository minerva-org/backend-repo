package com.minerva.api.service;

import java.time.Instant;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Optional;
import java.util.Random;
import java.util.Set;
import java.util.stream.Collectors;

import org.springframework.http.HttpStatus;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import com.minerva.api.dto.IntentoDTO;
import com.minerva.api.dto.IntentoEstadoDTO;
import com.minerva.api.dto.AlumnoDesgloseDTO;
import com.minerva.api.dto.OpcionAlumnoDTO;
import com.minerva.api.dto.PreguntaAlumnoDTO;
import com.minerva.api.dto.RespuestaRequestDTO;
import com.minerva.api.model.Intento;
import com.minerva.api.model.IntentoDetalle;
import com.minerva.api.model.Opcion;
import com.minerva.api.model.Pregunta;
import com.minerva.api.model.Quiz;
import com.minerva.api.model.QuizXPregunta;
import com.minerva.api.repository.AlumnoRepository;
import com.minerva.api.repository.GrupoRepository;
import com.minerva.api.repository.IntentoDetalleRepository;
import com.minerva.api.repository.IntentoRepository;
import com.minerva.api.repository.OpcionRepository;
import com.minerva.api.repository.QuizRepository;
import com.minerva.api.repository.QuizXPreguntaRepository;
import com.minerva.api.repository.QuizAlumnoPreguntaResumenRepository;
import com.minerva.api.mapper.MapperAlumnoDesgloseResumen;

import jakarta.persistence.EntityNotFoundException;
import lombok.RequiredArgsConstructor;

@Service
@RequiredArgsConstructor
public class IntentoService {

    private final IntentoRepository intentoRepository;
    private final IntentoDetalleRepository detalleRepository;
    private final QuizRepository quizRepository;
    private final GrupoRepository grupoRepository;
    private final AlumnoRepository alumnoRepository;
    private final QuizXPreguntaRepository quizXPreguntaRepository;
    private final OpcionRepository opcionRepository;
    private final QuizAlumnoPreguntaResumenRepository
            alumnoPreguntaResumenRepository;

    public record Resultado(long correctas, long enBlanco, long total) {
    }

    @Transactional
    public IntentoDTO iniciarOReanudar(String quizId, String alumnoId) {
        Quiz quiz = quizRepository.findById(quizId)
                .orElseThrow(() -> new EntityNotFoundException("Quiz no encontrado con el id: " + quizId));

        if (!grupoRepository.existsByIdAndAlumnos_Id(quiz.getGrupo().getId(), alumnoId)) {
            throw new AccessDeniedException("No perteneces al grupo de este quiz");
        }

        Optional<Intento> existente = intentoRepository.findByQuizIdAndAlumnoId(quizId, alumnoId);
        Intento intento;

        if (existente.isPresent()) {
            intento = existente.get();
            if (intento.getFechaEnvio() == null && vencido(quiz)) {
                cerrar(intento);
            }
        } else {
            Instant ahora = Instant.now();
            if (ahora.isBefore(quiz.getFechaInicio())) {
                throw new IllegalStateException("El quiz aún no está disponible");
            }
            if (ahora.isAfter(quiz.getFechaFinalizacion())) {
                throw new IllegalStateException("El quiz ya cerró");
            }
            if (quizXPreguntaRepository.countByQuizId(quizId) == 0) {
                throw new IllegalStateException("El quiz no tiene preguntas");
            }

            intento = new Intento();
            intento.setQuiz(quiz);
            intento.setFechaInicio(ahora);
            intento.setAlumno(alumnoRepository.getReferenceById(alumnoId));
            intento = intentoRepository.save(intento);
        }

        return estado(intento);
    }

    @Transactional
    public IntentoDTO responder(String quizId, String intentoId, String alumnoId,
            RespuestaRequestDTO body) {
        intentoRepository.lockById(intentoId);
        Intento intento = cargarIntento(quizId, intentoId, alumnoId);
        Quiz quiz = intento.getQuiz();

        if (intento.getFechaEnvio() != null) {
            throw new IllegalStateException("El intento ya fue finalizado");
        }
        if (vencido(quiz)) {
            cerrar(intento);
            return estado(intento);
        }

        int respondidas = (int) detalleRepository.countByIntentoId(intentoId);
        int total = (int) quizXPreguntaRepository.countByQuizId(quizId);
        if (respondidas >= total) {
            throw new IllegalStateException("Ya respondiste todas las preguntas; finaliza el intento");
        }

        Pregunta actual = preguntaActual(intento);
        if (!actual.getId().equals(body.getPreguntaId())) {
            throw new IllegalArgumentException("Esa no es la pregunta actual");
        }

        Opcion opcion = null;
        String opcionId = body.getOpcionId();
        if (opcionId != null && !opcionId.isBlank()) {
            opcion = opcionRepository.findByIdAndPreguntaId(opcionId, actual.getId())
                    .orElseThrow(() -> new IllegalArgumentException("La opción no pertenece a la pregunta"));
        }

        IntentoDetalle detalle = new IntentoDetalle();
        detalle.setIntento(intento);
        detalle.setPregunta(actual);
        detalle.setOpcionSeleccionada(opcion);
        // El conteo es el que el servidor fue registrando; el del cliente solo
        // cuenta si es mayor (clientes viejos que aún lo mandan).
        int delCliente = body.getCambiosPantalla() == null ? 0 : Math.max(0, body.getCambiosPantalla());
        detalle.setCambiosPantalla(Math.max(intento.getCambiosPantallaActual(), delCliente));
        intento.setCambiosPantallaActual(0);
        intentoRepository.save(intento);
        detalle.setEsCorrecto(opcion != null && Boolean.TRUE.equals(opcion.getEsCorrecta()));
        detalleRepository.save(detalle);

        return construirRespuesta(intento, respondidas + 1, total);
    }

    /**
     * Suma un cambio de pantalla. Si es la pregunta actual queda pendiente en el
     * intento hasta que la responda; si ya la respondió (estaba revisándola), se
     * suma a su detalle. Con el intento cerrado no hace nada.
     */
    @Transactional
    public void registrarCambioPantalla(String quizId, String intentoId, String alumnoId,
            String preguntaId) {
        intentoRepository.lockById(intentoId);
        Intento intento = cargarIntento(quizId, intentoId, alumnoId);
        if (intento.getFechaEnvio() != null || vencido(intento.getQuiz())) {
            return;
        }
        Optional<IntentoDetalle> respondida = preguntaId == null || preguntaId.isBlank()
                ? Optional.empty()
                : detalleRepository.findByIntentoIdAndPreguntaId(intentoId, preguntaId);
        if (respondida.isPresent()) {
            IntentoDetalle detalle = respondida.get();
            detalle.setCambiosPantalla(detalle.getCambiosPantalla() + 1);
            detalleRepository.save(detalle);
            return;
        }
        intento.setCambiosPantallaActual(intento.getCambiosPantallaActual() + 1);
        intentoRepository.save(intento);
    }

    @Transactional
    public Resultado finalizar(String quizId, String intentoId, String alumnoId) {
        Intento intento = cargarIntento(quizId, intentoId, alumnoId);
        if (intento.getFechaEnvio() == null) {
            cerrar(intento);
        }

        return new Resultado(
                detalleRepository.countByIntentoIdAndEsCorrectoTrue(intentoId),
                detalleRepository.countByIntentoIdAndOpcionSeleccionadaIsNull(intentoId),
                detalleRepository.countByIntentoId(intentoId));
    }

    @Transactional(readOnly = true)
    public List<IntentoEstadoDTO> misIntentos(String alumnoId) {
        return intentoRepository.findByAlumnoId(alumnoId).stream()
                .map(i -> new IntentoEstadoDTO(
                        i.getQuiz().getId(),
                        i.getId(),
                        i.getFechaEnvio() != null))
                .toList();
    }

    @Transactional(readOnly = true)
    public AlumnoDesgloseDTO detalleResultados(
            String quizId,
            String intentoId,
            String alumnoId) {
        Intento intento = cargarIntento(quizId, intentoId, alumnoId);
        if (intento.getFechaEnvio() == null) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT,
                    "Finaliza el quiz antes de consultar sus resultados.");
        }
        if (!vencido(intento.getQuiz())) {
            throw new ResponseStatusException(
                    HttpStatus.FORBIDDEN,
                    "Los resultados estarán disponibles al cerrar el quiz.");
        }
        return MapperAlumnoDesgloseResumen.toDesglose(
                alumnoPreguntaResumenRepository
                        .findByQuizIdAndAlumnoIdOrderByNumeroAsc(
                                quizId, alumnoId))
                .stream()
                .filter(detalle -> intentoId.equals(detalle.intentoId()))
                .findFirst()
                .orElseThrow(() -> new EntityNotFoundException(
                        "No se encontraron respuestas para este intento."));
    }

    private Intento cargarIntento(String quizId, String intentoId, String alumnoId) {
        Intento intento = intentoRepository.findById(intentoId)
                .orElseThrow(() -> new EntityNotFoundException("Intento no encontrado con el id: " + intentoId));
        if (!intento.getQuiz().getId().equals(quizId)) {
            throw new EntityNotFoundException("El intento no pertenece a este quiz");
        }
        if (!intento.getAlumno().getId().equals(alumnoId)) {
            throw new AccessDeniedException("Este intento no te pertenece");
        }
        return intento;
    }

    private boolean vencido(Quiz quiz) {
        return Instant.now().isAfter(quiz.getFechaFinalizacion());
    }

    private void cerrar(Intento intento) {
        Set<String> respondidas = detalleRepository.findByIntentoId(intento.getId()).stream()
                .map(d -> d.getPregunta().getId())
                .collect(Collectors.toSet());

        List<QuizXPregunta> preguntas = quizXPreguntaRepository.findByQuizIdOrderByIdAsc(intento.getQuiz().getId());
        // Los cambios pendientes son de la pregunta que tenía abierta al cerrarse.
        String abierta = ordenDelIntento(intento.getId(), preguntas).stream()
                .map(Pregunta::getId)
                .filter(id -> !respondidas.contains(id))
                .findFirst()
                .orElse(null);

        for (QuizXPregunta qp : preguntas) {
            if (!respondidas.contains(qp.getPregunta().getId())) {
                IntentoDetalle enBlanco = new IntentoDetalle();
                enBlanco.setIntento(intento);
                enBlanco.setPregunta(qp.getPregunta());
                enBlanco.setEsCorrecto(false);
                if (qp.getPregunta().getId().equals(abierta)) {
                    enBlanco.setCambiosPantalla(intento.getCambiosPantallaActual());
                }
                detalleRepository.save(enBlanco);
            }
        }
        intento.setCambiosPantallaActual(0);

        Instant limite = intento.getQuiz().getFechaFinalizacion();
        Instant ahora = Instant.now();
        intento.setFechaEnvio(ahora.isAfter(limite) ? limite : ahora);
        intentoRepository.save(intento);
    }

    /**
     * Orden de las preguntas para un intento: aleatorio entre alumnos, pero fijo
     * para el mismo intento (la semilla es su id), así al reanudar no cambia.
     */
    static List<Pregunta> ordenDelIntento(String intentoId, List<QuizXPregunta> filas) {
        List<Pregunta> orden = new ArrayList<>(filas.stream()
                .map(QuizXPregunta::getPregunta)
                .toList());
        Collections.shuffle(orden, new Random(("preguntas:" + intentoId).hashCode()));
        return orden;
    }

    /** Primera pregunta sin responder según el orden del intento. */
    private Pregunta preguntaActual(Intento intento) {
        Set<String> respondidas = detalleRepository.findByIntentoId(intento.getId()).stream()
                .map(d -> d.getPregunta().getId())
                .collect(Collectors.toSet());
        return ordenDelIntento(intento.getId(),
                quizXPreguntaRepository.findByQuizIdOrderByIdAsc(intento.getQuiz().getId()))
                .stream()
                .filter(pregunta -> !respondidas.contains(pregunta.getId()))
                .findFirst()
                .orElseThrow(() -> new IllegalStateException("No quedan preguntas por responder"));
    }

    private IntentoDTO estado(Intento intento) {
        String quizId = intento.getQuiz().getId();
        int respondidas = (int) detalleRepository.countByIntentoId(intento.getId());
        int total = (int) quizXPreguntaRepository.countByQuizId(quizId);
        return construirRespuesta(intento, respondidas, total);
    }

    private IntentoDTO construirRespuesta(Intento intento, int respondidas, int total) {
        Quiz quiz = intento.getQuiz();
        boolean finalizado = intento.getFechaEnvio() != null;
        PreguntaAlumnoDTO actual = null;

        if (!finalizado && respondidas < total) {
            Pregunta p = preguntaActual(intento);
            List<OpcionAlumnoDTO> opciones = new ArrayList<>(
                    opcionRepository.findByPreguntaIdOrderByIdAsc(p.getId())
                    .stream()
                    .map(o -> new OpcionAlumnoDTO(o.getId(), o.getDescripcion()))
                    .toList());
            Collections.shuffle(opciones,
                    new Random((intento.getId() + ":" + p.getId()).hashCode()));
            actual = new PreguntaAlumnoDTO(p.getId(), p.getDescripcion(), respondidas + 1, total, opciones);
        }

        return new IntentoDTO(intento.getId(), quiz.getId(), quiz.getFechaFinalizacion(),
                finalizado, actual);
    }
}