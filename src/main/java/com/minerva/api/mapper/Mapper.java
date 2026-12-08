package com.minerva.api.mapper;

import java.util.Collections;

import com.minerva.api.dto.ConceptoDTO;
import com.minerva.api.dto.ConfiguracionDTO;
import com.minerva.api.dto.DocumentoDTO;
import com.minerva.api.dto.GrupoDTO;
import com.minerva.api.dto.MateriaDTO;
import com.minerva.api.dto.OpcionDTO;
import com.minerva.api.dto.PeriodoDTO;
import com.minerva.api.dto.PersonaDatosCompletosResponseDTO;
import com.minerva.api.dto.PersonaResponseDTO;
import com.minerva.api.dto.PlantelDTO;
import com.minerva.api.dto.PreguntaDTO;
import com.minerva.api.dto.QuizDTO;
import com.minerva.api.dto.QuizXPreguntaDTO;
import com.minerva.api.dto.TemaDTO;
import com.minerva.api.dto.UnidadDTO;
import com.minerva.api.dto.InstitucionDTO;
import com.minerva.api.model.Alumno;
import com.minerva.api.model.Concepto;
import com.minerva.api.model.Configuracion;
import com.minerva.api.model.Docente;
import com.minerva.api.model.Documento;
import com.minerva.api.model.Grupo;
import com.minerva.api.model.Materia;
import com.minerva.api.model.Opcion;
import com.minerva.api.model.Periodo;
import com.minerva.api.model.Persona;
import com.minerva.api.model.Plantel;
import com.minerva.api.model.Pregunta;
import com.minerva.api.model.Quiz;
import com.minerva.api.model.QuizXPregunta;
import com.minerva.api.model.Tema;
import com.minerva.api.model.Unidad;
import com.minerva.api.model.Institucion;

public class Mapper {
    private static String nombreCompletoPersona(Persona persona) {
        if (persona == null) {
            return null;
        }
        return java.util.stream.Stream.of(
                persona.getNombre(),
                persona.getApellidoPaterno(),
                persona.getApellidoMaterno())
                .filter(nombre -> nombre != null && !nombre.isBlank())
                .collect(java.util.stream.Collectors.joining(" "));
    }

    public static PlantelDTO toDTO(Plantel plantel) {
        if (plantel == null)
            return null;

        return PlantelDTO.builder()
                .id(plantel.getId())
                .nombre(plantel.getNombre())
                .calle(plantel.getCalle())
                .colonia(plantel.getColonia())
                .municipio(plantel.getMunicipio())
                .estado(plantel.getEstado())
                .codigoPostal(plantel.getCodigoPostal())
                .institucionId(plantel.getInstitucion() != null ? plantel.getInstitucion().getId() : null)
                .activo(plantel.getActivo())
                .build();
    }

    public static InstitucionDTO toDTO(Institucion institucion) {
        if (institucion == null)
            return null;

        return InstitucionDTO.builder()
                .id(institucion.getId())
                .nombre(institucion.getNombre())
                .activo(institucion.getActivo())
                .build();
    }

    public static PersonaResponseDTO toDTO(Persona persona) {
        if (persona == null)
            return null;

        PersonaResponseDTO.PersonaResponseDTOBuilder builder = PersonaResponseDTO.builder()
                .id(persona.getId())
                .nombre(persona.getNombre())
                .apellidoPaterno(persona.getApellidoPaterno())
                .apellidoMaterno(persona.getApellidoMaterno())
                .calle(persona.getCalle())
                .colonia(persona.getColonia())
                .municipio(persona.getMunicipio())
                .estado(persona.getEstado())
                .codigoPostal(persona.getCodigoPostal())
                .numeroTelefono(persona.getNumeroTelefono())
                .email(persona.getEmail())
                .rol(persona.getRol())
                .activo(persona.getActivo())
                .plantelId(persona.getPlantel() != null
                        ? persona.getPlantel().getId()
                        : null);

        if (persona instanceof Docente docente) {
            builder.carrera(docente.getCarrera())
                    .tituloEdu(docente.getTituloEdu());
        }
        if (persona instanceof Alumno alumno) {
            builder.nombreTutor(alumno.getNombreTutor())
                    .numeroTutor(alumno.getNumeroTutor())
                    .fechaIngreso(alumno.getFechaIngreso());
        }

        return builder.build();
    }

    public static PersonaResponseDTO toDTO(Persona persona, String password) {
        return toDTO(persona);
    }

    public static PersonaDatosCompletosResponseDTO todoPersonaDTO(Persona persona) {
        if (persona == null)
            return null;

        return new PersonaDatosCompletosResponseDTO(
                persona.getId(),
                persona.getNombre(),
                persona.getApellidoPaterno(),
                persona.getApellidoMaterno(),
                persona.getEmail(),
                persona.getRol(),
                persona.getColonia(),
                persona.getMunicipio(),
                persona.getEstado(),
                persona.getCodigoPostal(),
                persona.getNumeroTelefono());
    }

    public static MateriaDTO toDTO(Materia materia) {
        if (materia == null)
            return null;

        return MateriaDTO.builder()
                .id(materia.getId())
                .nombre(materia.getNombre())
                .prefijo(materia.getPrefijo())
                .planEstudioId(materia.getPlanEstudio() != null ? materia.getPlanEstudio().getId() : null)
                .plantelId((materia.getPlantelId()))
                .materiaBaseId(materia.getMateriaBaseId())
                .documentoMateriaId(materia.getDocumentoMateria() != null
                        ? materia.getDocumentoMateria().getId()
                        : null)
                .documentoMateriaNombre(materia.getDocumentoMateria() != null
                        ? materia.getDocumentoMateria().getOriginalFilename()
                        : null)
                .activo(materia.getActivo())
                .build();
    }

    public static UnidadDTO toDTO(Unidad unidad) {
        if (unidad == null)
            return null;

        return UnidadDTO.builder()
                .id(unidad.getId())
                .nombre(unidad.getNombre())
                .numero(unidad.getOrden())
                .idMateria(unidad.getMateria() != null ? unidad.getMateria().getId() : null)
                .build();
    }

    public static TemaDTO toDTO(Tema tema) {
        if (tema == null)
            return null;

        return TemaDTO.builder()
                .id(tema.getId())
                .nombre(tema.getNombre())
                .numero(tema.getOrden())
                .unidadId(tema.getUnidad() != null ? tema.getUnidad().getId() : null)
                .build();
    }

    public static ConceptoDTO toDTO(Concepto concepto) {
        if (concepto == null)
            return null;

        return ConceptoDTO.builder()
                .id(concepto.getId())
                .nombre(concepto.getNombre())
                .temaId(concepto.getTema() != null ? concepto.getTema().getId() : null)
                .build();
    }

    public static QuizDTO toDTO(Quiz quiz) {
        if (quiz == null)
            return null;

        return QuizDTO.builder()
                .id(quiz.getId())
                .nombre(quiz.getNombre())
                .fechaCreacion(quiz.getFechaCreacion())
                .fechaInicio(quiz.getFechaInicio())
                .fechaFinalizacion(quiz.getFechaFinalizacion())
                .grupoId(quiz.getGrupo() != null ? quiz.getGrupo().getId() : null)
                .build();
    }

    public static PreguntaDTO toDTO(Pregunta pregunta) {
        if (pregunta == null)
            return null;

        return PreguntaDTO.builder()
                .id(pregunta.getId())
                .descripcion(pregunta.getDescripcion())
                .conceptoId(pregunta.getConcepto() != null ? pregunta.getConcepto().getId() : null)
                .build();
    }

    public static QuizXPreguntaDTO toDTO(QuizXPregunta quizXPregunta) {
        if (quizXPregunta == null)
            return null;

        return QuizXPreguntaDTO.builder()
                .id(quizXPregunta.getId())
                .quizId(quizXPregunta.getQuiz() != null ? quizXPregunta.getQuiz().getId() : null)
                .preguntaId(quizXPregunta.getPregunta() != null ? quizXPregunta.getPregunta().getId() : null)
                .build();
    }

    public static OpcionDTO toDTO(Opcion opcion) {
        if (opcion == null)
            return null;

        return OpcionDTO.builder()
                .id(opcion.getId())
                .descripcion(opcion.getDescripcion())
                .esCorrecta(opcion.getEsCorrecta())
                .preguntaId(opcion.getPregunta() != null ? opcion.getPregunta().getId() : null)
                .build();
    }

    public static GrupoDTO toDTO(Grupo grupo) {
        if (grupo == null)
            return null;

        return GrupoDTO.builder()
                .id(grupo.getId())
                .claveGrupo(grupo.getClaveGrupo())
                .nombre(grupo.getNombre())
                .periodoId(grupo.getPeriodo().getId())
                .periodoDescripcion(grupo.getPeriodo().getDescripcion())
                .periodoCurso(grupo.getPeriodo().getCurso())
                .activo(grupo.isActivo())
                .materiaId(grupo.getMateria().getId())
                .materiaNombre(grupo.getMateria().getNombre())
                .docenteId(grupo.getDocente() != null ? grupo.getDocente().getId() : null)
                .plantelId(grupo.getPlantel() != null ? grupo.getPlantel().getId() : null)
                .alumnosIds(grupo.getAlumnos() == null ? Collections.emptyList()
                        : grupo.getAlumnos().stream().map(Persona::getId).toList())
                .docenteNombre(nombreCompletoPersona(grupo.getDocente()))
                .docenteEmail(grupo.getDocente() != null
                        ? grupo.getDocente().getEmail()
                        : null)
                .build();
    }

    public static PeriodoDTO toDTO(Periodo periodo) {
        if (periodo == null)
            return null;

        return new PeriodoDTO(
                periodo.getId(),
                periodo.getDescripcion(),
                periodo.getCurso(),
                periodo.getFechaInicio(),
                periodo.getFechaFin(),
                periodo.getFechaCreacion());
    }

    public static ConfiguracionDTO toDTO(Configuracion configuracion) {
        if (configuracion == null)
            return null;

        return new ConfiguracionDTO(
                configuracion.getId(),
                configuracion.getValor(),
                configuracion.getDescripcion(),
                configuracion.getFechaActualizacion());
    }

    public static DocumentoDTO toDTO(Documento documento) {
        if (documento == null)
            return null;

        return new DocumentoDTO(
                documento.getId(),
                documento.getObjectKey(),
                documento.getOriginalFilename(),
                documento.getContentType(),
                documento.getSizeBytes(),
                documento.getChecksumSha256(),
                documento.getUploadedBy(),
                documento.getCreatedAt());
    }
}
