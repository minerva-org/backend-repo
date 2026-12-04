package com.minerva.api.service;

import java.util.List;
import java.util.Comparator;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

import com.minerva.api.dto.AlumnoGrupoDTO;
import com.minerva.api.dto.GrupoDTO;
import com.minerva.api.mapper.Mapper;
import com.minerva.api.model.Configuracion;
import com.minerva.api.model.Grupo;
import com.minerva.api.model.Materia;
import com.minerva.api.model.Periodo;
import com.minerva.api.model.Persona;
import com.minerva.api.model.Plantel;
import com.minerva.api.User.Roles;
import com.minerva.api.User.User;
import com.minerva.api.repository.ConfiguracionRepository;
import com.minerva.api.repository.GrupoRepository;
import com.minerva.api.repository.MateriaRepository;
import com.minerva.api.repository.PeriodoRepository;
import com.minerva.api.repository.PersonaRepository;
import com.minerva.api.repository.PlantelRepository;
import com.minerva.api.security.RolAutorizacion;

import jakarta.persistence.EntityNotFoundException;
import lombok.RequiredArgsConstructor;

@Service
@RequiredArgsConstructor
public class GrupoServiceImpl implements GrupoService {

    private final GrupoRepository grupoRepository;
    private final PersonaRepository personaRepository;
    private final PlantelRepository plantelRepository;
    private final MateriaRepository materiaRepository;
    private final CurriculoInicialGrupoService curriculoInicialGrupoService;
    private final PeriodoRepository periodoRepository;
    private final ConfiguracionRepository configuracionRepository;

    private boolean esDocenteValido(Persona persona) {
        return persona.getRol() == Roles.DOCENTE || persona.getRol() == Roles.COORDINADOR;
    }

    private void validarAlumnoActivo(Persona alumno) {
        if (!Boolean.TRUE.equals(alumno.getActivo())) {
            throw new IllegalArgumentException("No se puede agregar un alumno desactivado al grupo.");
        }
    }

    private Grupo buscarGrupoPorIdOClave(String identificador) {
        return grupoRepository.findByIdOrClaveGrupo(identificador)
                .orElseThrow(() -> new EntityNotFoundException("Grupo no encontrado con el id: " + identificador));
    }

    @Override
    @Transactional
    public GrupoDTO saveGrupo(GrupoDTO grupoDTO) {
        return saveGrupo(grupoDTO, null);
    }

    @Override
    @Transactional
    public GrupoDTO saveGrupo(GrupoDTO grupoDTO, User usuario) {
        if (usuario != null) {
            Roles rol = RolAutorizacion.obtenerRol(usuario);
            if (rol != Roles.ADMIN
                    && rol != Roles.DEV
                    && rol != Roles.DIRECTOR_GENERAL
                    && rol != Roles.DIRECTOR_PLANTEL
                    && rol != Roles.COORDINADOR) {
                throw new ResponseStatusException(
                        HttpStatus.FORBIDDEN,
                        "No tienes permiso para crear grupos.");
            }
            if (rol == Roles.DIRECTOR_PLANTEL || rol == Roles.COORDINADOR) {
                Long plantelUsuario = usuario.getPersona().getPlantel() != null
                        ? usuario.getPersona().getPlantel().getId()
                        : null;
                if (plantelUsuario == null) {
                    throw new ResponseStatusException(
                            HttpStatus.FORBIDDEN,
                            "No tienes un plantel asignado.");
                }
                if (grupoDTO.getPlantelId() != null
                        && !grupoDTO.getPlantelId().equals(plantelUsuario)) {
                    throw new ResponseStatusException(
                            HttpStatus.FORBIDDEN,
                            "Solo puedes crear grupos en tu plantel.");
                }
                grupoDTO.setPlantelId(plantelUsuario);
            }
        }

        Grupo grupo = new Grupo();
        if (grupoDTO.getId() == null || grupoDTO.getId().isBlank()) {
            throw new IllegalArgumentException("El id es obligatorio");
        }
        String id = grupoDTO.getId().trim();
        if (grupoRepository.existsById(id)) {
            throw new IllegalArgumentException("Ya existe un grupo con ese Id: " + id);
        }

        if (grupoDTO.getClaveGrupo() == null || grupoDTO.getClaveGrupo().isBlank()) {
            throw new IllegalArgumentException("La clave de grupo es obligatoria");
        }
        String claveGrupo = grupoDTO.getClaveGrupo().trim();
        if (grupoRepository.existsByClaveGrupoIgnoreCase(claveGrupo)) {
            throw new IllegalArgumentException("Ya existe un grupo con esa clave: " + claveGrupo);
        }

        if (grupoDTO.getNombre() == null || grupoDTO.getNombre().isBlank()) {
            throw new IllegalArgumentException("El nombre es obligatorio");
        }
        String nombre = grupoDTO.getNombre().trim();

        if (grupoDTO.getMateriaId() == null || grupoDTO.getMateriaId().isBlank()) {
            throw new IllegalArgumentException("La materia es obligatoria");
        }
        Materia materia = materiaRepository.findById(grupoDTO.getMateriaId())
                .orElseThrow(() -> new EntityNotFoundException(
                        "La materia no fue encontrada con el id: " + grupoDTO.getMateriaId()));
        if (!Boolean.TRUE.equals(materia.getActivo())) {
            throw new IllegalArgumentException("No se puede crear un grupo con una materia desactivada.");
        }
        grupo.setMateria(materia);

        if (grupoDTO.getDocenteId() != null && !grupoDTO.getDocenteId().isBlank()) {
            // throw new IllegalArgumentException("El docente es obligatorio");
            String docenteId = grupoDTO.getDocenteId().trim();
            Persona docente = personaRepository.findById(docenteId)
                    .orElseThrow(() -> new EntityNotFoundException("Persona no encontrada con el id: " + docenteId));
            if (!esDocenteValido(docente)) {
                throw new IllegalArgumentException("La persona indicada no tiene un rol de docente o coordinador");
            }
            if (docente.getPlantel() != null
                    && docente.getPlantel().getId() != null
                    && !docente.getPlantel().getId().equals(grupoDTO.getPlantelId())) {
                throw new ResponseStatusException(
                        HttpStatus.FORBIDDEN,
                        "El docente no pertenece al plantel del grupo.");
            }
            grupo.setDocente(docente);
        }

        if (grupoDTO.getPlantelId() == null) {
            throw new IllegalArgumentException("El plantel es obligatorio");
        }
        Plantel plantel = plantelRepository.findById(grupoDTO.getPlantelId())
                .orElseThrow(() -> new EntityNotFoundException(
                        "Plantel no encontrado con el id: " + grupoDTO.getPlantelId()));
        if (materia.getPlantelId() != null
                && !materia.getPlantelId().equals(grupoDTO.getPlantelId())) {
            throw new ResponseStatusException(
                    HttpStatus.FORBIDDEN,
                    "La materia no pertenece al plantel del grupo.");
        }

        Configuracion configuracionPeriodo = configuracionRepository.findById("PERIODO")
                .orElseThrow(() -> new EntityNotFoundException(
                        "No se encontró la configuración del periodo activo."));

        Periodo periodoActivo = periodoRepository.findById(configuracionPeriodo.getValor())
                .orElseThrow(() -> new EntityNotFoundException(
                        "No se encontró el periodo académico configurado como activo."));

        grupo.setId(id);
        grupo.setClaveGrupo(claveGrupo);
        grupo.setNombre(nombre);
        grupo.setActivo(grupoDTO.getActivo() != null ? grupoDTO.getActivo() : true);
        grupo.setPlantel(plantel);
        grupo.setPeriodo(periodoActivo);

        if (grupoDTO.getAlumnosIds() != null) {
            for (String alumnoId : grupoDTO.getAlumnosIds()) {
                if (alumnoId == null || alumnoId.isBlank())
                    continue;
                Persona alumno = personaRepository.findById(alumnoId.trim())
                        .orElseThrow(() -> new EntityNotFoundException("Persona no encontrada con el id: " + alumnoId));
                if (alumno.getRol() != Roles.ALUMNO) {
                    throw new IllegalArgumentException("La persona indicada no tiene rol de alumno");
                }
                validarAlumnoActivo(alumno);
                grupo.addAlumno(alumno);
            }
        }

        Grupo grupoGuardado = grupoRepository.save(grupo);
        curriculoInicialGrupoService.initializeFromMateria(grupoGuardado, materia);
        return Mapper.toDTO(grupoGuardado);
    }



    @Override
    @Transactional
    public GrupoDTO updateGrupo(String grupoId, GrupoDTO grupoDTO) {
        Grupo grupo = grupoRepository.findById(grupoId)
                .orElseThrow(() -> new EntityNotFoundException("Grupo no encontrado con el id: " + grupoId));

        if (grupoDTO.getClaveGrupo() != null) {
            String claveGrupo = grupoDTO.getClaveGrupo().trim();
            if (claveGrupo.isEmpty()) {
                throw new IllegalArgumentException("La clave de grupo no puede estar vacía");
            }
            if (grupoRepository.existsByClaveGrupoIgnoreCaseAndIdNot(claveGrupo, grupoId)) {
                throw new IllegalArgumentException("Ya existe un grupo con esa clave: " + claveGrupo);
            }
            grupo.setClaveGrupo(claveGrupo);
        }

        if (grupoDTO.getNombre() != null) {
            String nombre = grupoDTO.getNombre().trim();
            if (nombre.isEmpty()) {
                throw new IllegalArgumentException("El nombre no puede estar vacío");
            }
            grupo.setNombre(nombre);
        }

        if (grupoDTO.getActivo() != null) {
            grupo.setActivo(grupoDTO.getActivo());
        }

        if (grupoDTO.getDocenteId() != null) {
            String docenteId = grupoDTO.getDocenteId().trim();
            Persona docente = personaRepository.findById(docenteId)
                    .orElseThrow(() -> new EntityNotFoundException("No existe una persona con el id: " + docenteId));
            if (!esDocenteValido(docente)) {
                throw new IllegalArgumentException("La persona indicada no tiene un rol de docente o coordinador");
            }
            grupo.setDocente(docente);
        }

        if (grupoDTO.getPlantelId() != null) {
            Plantel plantel = plantelRepository.findById(grupoDTO.getPlantelId())
                    .orElseThrow(() -> new EntityNotFoundException(
                            "Plantel no encontrado con el id: " + grupoDTO.getPlantelId()));
            grupo.setPlantel(plantel);
        }

        if (grupoDTO.getAlumnosIds() != null) {
            for (String alumnoId : grupoDTO.getAlumnosIds()) {
                if (alumnoId == null || alumnoId.isBlank())
                    continue;
                Persona alumno = personaRepository.findById(alumnoId.trim())
                        .orElseThrow(() -> new EntityNotFoundException("Persona no encontrada con el id: " + alumnoId));
                if (alumno.getRol() != Roles.ALUMNO) {
                    throw new IllegalArgumentException("La persona indicada no tiene rol de alumno");
                }
                validarAlumnoActivo(alumno);
                grupo.addAlumno(alumno);
            }
        }

        return Mapper.toDTO(grupoRepository.save(grupo));
    }

    @Override
    @Transactional
    public void deleteGrupo(String grupoId) {
        Grupo grupo = grupoRepository.findById(grupoId)
                .orElseThrow(() -> new EntityNotFoundException("Grupo no encontrado con el id: " + grupoId));

        grupoRepository.delete(grupo);
    }

    @Override
    @Transactional(readOnly = true)
    public List<GrupoDTO> findAll() {
        return grupoRepository.findAll()
                .stream()
                .map(Mapper::toDTO)
                .toList();
    }

    @Override
    @Transactional(readOnly = true)
    public List<GrupoDTO> findAll(User usuario) {
        Roles rol = RolAutorizacion.obtenerRol(usuario);

        if (rol == Roles.ADMIN || rol == Roles.DEV || rol == Roles.DIRECTOR_GENERAL) {
            return findAll();
        }

        if (rol == Roles.DIRECTOR_PLANTEL || rol == Roles.COORDINADOR
                || rol == Roles.DOCENTE) {
            Long plantelUsuario = usuario != null
                    && usuario.getPersona() != null
                    && usuario.getPersona().getPlantel() != null
                            ? usuario.getPersona().getPlantel().getId()
                            : null;
            if (plantelUsuario == null) {
                throw new ResponseStatusException(
                        HttpStatus.FORBIDDEN,
                        "No tienes un plantel asignado.");
            }
            return findAllByPlantelId(plantelUsuario);
        }

        throw new ResponseStatusException(
                HttpStatus.FORBIDDEN,
                "No tienes permiso para consultar grupos.");
    }

    @Override
    @Transactional(readOnly = true)
    public GrupoDTO getGrupoById(String grupoId) {
        return Mapper.toDTO(buscarGrupoPorIdOClave(grupoId));
    }

    @Override
    @Transactional(readOnly = true)
    public List<GrupoDTO> findAllByDocenteId(String docenteId) {
        if (!personaRepository.existsById(docenteId)) {
            throw new EntityNotFoundException("Persona no encontrada con el id: " + docenteId);
        }
        return grupoRepository.findByDocenteId(docenteId)
                .stream()
                .map(Mapper::toDTO)
                .toList();
    }

    @Override
    @Transactional(readOnly = true)
    public List<GrupoDTO> findAllByPlantelId(Long plantelId) {
        if (plantelId == null) {
            return findAll();
        }
        return grupoRepository.findByPlantelId(plantelId)
                .stream()
                .map(Mapper::toDTO)
                .toList();
    }

    @Override
    @Transactional(readOnly = true)
    public List<GrupoDTO> findAllByPlantelId(Long plantelId, User usuario) {
        Roles rol = RolAutorizacion.obtenerRol(usuario);

        if (rol == Roles.ADMIN || rol == Roles.DEV || rol == Roles.DIRECTOR_GENERAL) {
            return findAllByPlantelId(plantelId);
        }

        if (rol == Roles.DIRECTOR_PLANTEL || rol == Roles.COORDINADOR
                || rol == Roles.DOCENTE) {
            Long plantelUsuario = usuario != null
                    && usuario.getPersona() != null
                    && usuario.getPersona().getPlantel() != null
                            ? usuario.getPersona().getPlantel().getId()
                            : null;
            if (plantelUsuario == null) {
                throw new ResponseStatusException(
                        HttpStatus.FORBIDDEN,
                        "No tienes un plantel asignado.");
            }
            if (plantelId != null && !plantelUsuario.equals(plantelId)) {
                throw new ResponseStatusException(
                        HttpStatus.FORBIDDEN,
                        "No tienes permiso para consultar grupos de otro plantel.");
            }
            return findAllByPlantelId(plantelUsuario);
        }

        throw new ResponseStatusException(
                HttpStatus.FORBIDDEN,
                "No tienes permiso para consultar grupos.");
    }

    @Override
    @Transactional(readOnly = true)
    public List<GrupoDTO> findAllByAlumnoId(String alumnoId) {
        Persona alumno = personaRepository.findById(alumnoId)
                .orElseThrow(() -> new EntityNotFoundException("Persona no encontrada con el id: " + alumnoId));

        if (alumno.getRol() != Roles.ALUMNO) {
            throw new IllegalArgumentException("La persona indicada no tiene rol de alumno");
        }

        return grupoRepository.findByAlumnos_Id(alumnoId)
                .stream()
                .map(Mapper::toDTO)
                .toList();
    }

    @Override
    @Transactional(readOnly = true)
    public List<GrupoDTO> findAllByUsuario(User usuario) {
        if (usuario == null || usuario.getPersona() == null) {
            throw new IllegalArgumentException("Usuario no autenticado.");
        }

        Persona persona = usuario.getPersona();
        if (persona.getRol() == Roles.ALUMNO) {
            return findAllByAlumnoId(persona.getId());
        }
        if (persona.getRol() == Roles.DOCENTE || persona.getRol() == Roles.COORDINADOR) {
            return findAllByDocenteId(persona.getId());
        }
        throw new IllegalArgumentException("El usuario no tiene grupos asignados por persona.");
    }

    @Override
    @Transactional(readOnly = true)
    public List<String> getAlumnosIdsDeGrupo(String grupoId) {
        Grupo grupo = buscarGrupoPorIdOClave(grupoId);

        return grupo.getAlumnos().stream()
                .map(alumno -> alumno.getId())
                .toList();
    }

    @Override
    @Transactional(readOnly = true)
    public List<AlumnoGrupoDTO> getAlumnosDetalleDeGrupo(String grupoId) {
        Grupo grupo = buscarGrupoPorIdOClave(grupoId);

        return grupo.getAlumnos().stream()
                .sorted(Comparator.comparing((Persona alumno) -> alumno.getApellidoPaterno())
                        .thenComparing((Persona alumno) -> alumno.getNombre()))
                .map(alumno -> new AlumnoGrupoDTO(alumno.getId(), alumno.getNombre(), alumno.getApellidoPaterno()))
                .toList();
    }

    @Override
    @Transactional
    public void agregarAlumno(String grupoId, String alumnoId) {
        Grupo grupo = grupoRepository.findById(grupoId)
                .orElseThrow(() -> new EntityNotFoundException("Grupo no encontrado con el id: " + grupoId));
        Persona alumno = personaRepository.findById(alumnoId)
                .orElseThrow(() -> new EntityNotFoundException("Persona no encontrada con el id: " + alumnoId));

        if (alumno.getRol() != Roles.ALUMNO) {
            throw new IllegalArgumentException("La persona indicada no tiene rol de alumno");
        }
        if (grupo.getAlumnos().contains(alumno)) {
            throw new IllegalArgumentException("El alumno ya pertenece a este grupo");
        }
        grupo.addAlumno(alumno);
        grupoRepository.save(grupo);
    }

    @Override
    @Transactional
    public void quitarAlumno(String grupoId, String alumnoId) {
        Grupo grupo = grupoRepository.findById(grupoId)
                .orElseThrow(() -> new EntityNotFoundException("Grupo no encontrado con el id: " + grupoId));
        Persona alumno = personaRepository.findById(alumnoId)
                .orElseThrow(() -> new EntityNotFoundException("Persona no encontrada con el id: " + alumnoId));

        if (!grupo.getAlumnos().contains(alumno)) {
            throw new IllegalArgumentException("El alumno no pertenece a este grupo");
        }
        grupo.removeAlumno(alumno);
        grupoRepository.save(grupo);
    }

    @Override 
    @Transactional 
    public int desactivarGruposCambioPeriodo(Periodo periodo){
        if(periodo == null) throw new IllegalArgumentException("No se recibió ningún periodo");

        Periodo periodoRecibido = periodoRepository.findById(periodo.getId())
            .orElseThrow(() -> new EntityNotFoundException("No se encontró el periodo enviado"));

        int gruposDesactivados = grupoRepository.desactivarActivosPorPeriodoId(periodoRecibido.getId());

        return gruposDesactivados;
    }
}