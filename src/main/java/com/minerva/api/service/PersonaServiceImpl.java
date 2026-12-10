package com.minerva.api.service;

import java.util.Collection;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.regex.Pattern;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.minerva.api.User.User;
import com.minerva.api.dto.PersonaDatosCompletosResponseDTO;
import com.minerva.api.dto.PersonaRequestDTO;
import com.minerva.api.dto.PersonaResponseDTO;
import com.minerva.api.mapper.Mapper;
import com.minerva.api.model.Alumno;
import com.minerva.api.model.Docente;
import com.minerva.api.model.Persona;
import com.minerva.api.model.Plantel;
import com.minerva.api.User.Roles;
import com.minerva.api.repository.PersonaRepository;
import com.minerva.api.repository.PlantelRepository;
import com.minerva.api.User.UserRepository;
import com.minerva.api.security.RolAutorizacion;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

import jakarta.persistence.EntityManager;
import jakarta.persistence.EntityNotFoundException;
import lombok.RequiredArgsConstructor;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;

@Service
@RequiredArgsConstructor
public class PersonaServiceImpl implements PersonaService {

    private static final Set<Roles> ROLES_CON_PASSWORD_PERSONAL = Set.of(
            Roles.DOCENTE,
            Roles.COORDINADOR,
            Roles.DIRECTOR_PLANTEL,
            Roles.ALUMNO);

    private final PersonaRepository personaRepository;
    private final PlantelRepository plantelRepository;
    private final UserRepository userRepository;
    private final PasswordEncoder passwordEncoder;
    private final EntityManager entityManager;

    private Long obtenerPlantelUsuario(User usuario) {
        return usuario != null && usuario.getPersona() != null
                && usuario.getPersona().getPlantel() != null
                        ? usuario.getPersona().getPlantel().getId()
                        : null;
    }

    private Long resolverPlantelPermitido(Long plantelSolicitado, User usuario) {
        Roles rol = RolAutorizacion.obtenerRol(usuario);
        if (rol == Roles.DIRECTOR_PLANTEL || rol == Roles.COORDINADOR
                || rol == Roles.DOCENTE || rol == Roles.ALUMNO) {
            Long plantelUsuario = obtenerPlantelUsuario(usuario);
            if (plantelUsuario == null) {
                throw new ResponseStatusException(
                        HttpStatus.FORBIDDEN,
                        "No tienes un plantel asignado.");
            }
            if (plantelSolicitado != null && !plantelSolicitado.equals(plantelUsuario)) {
                throw new ResponseStatusException(
                        HttpStatus.FORBIDDEN,
                        "No tienes permiso para consultar personas de este plantel.");
            }
            return plantelUsuario;
        }
        if (plantelSolicitado == null) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "Se requiere el plantel solicitado.");
        }
        return plantelSolicitado;
    }

    private static final Pattern PASSWORD_SEGURA =
            Pattern.compile("^(?=.*[a-z])(?=.*[A-Z])(?=.*\\d)(?=.*[^A-Za-z0-9]).{8,}$");

    /** Roles a los que cada rol administrador puede cambiar la contraseña, solo en su plantel. */
    private static final Map<Roles, Set<Roles>> ROLES_PASSWORD_ADMINISTRABLE = Map.of(
            Roles.DIRECTOR_PLANTEL, Set.of(Roles.COORDINADOR, Roles.DOCENTE, Roles.ALUMNO),
            Roles.COORDINADOR, Set.of(Roles.DOCENTE, Roles.ALUMNO));

    @Override
    @Transactional
    public void cambiarPassword(String personaId, String nuevaPassword, User usuario) {
        Persona persona = personaRepository.findById(personaId)
                .orElseThrow(() -> new EntityNotFoundException("Persona no encontrada con el id: " + personaId));

        Roles rolUsuario = RolAutorizacion.obtenerRol(usuario);
        boolean acceso = rolUsuario == Roles.DIRECTOR_GENERAL || rolUsuario == Roles.DEV
                || rolUsuario == Roles.ADMIN;
        if (!acceso) {
            Set<Roles> permitidos = ROLES_PASSWORD_ADMINISTRABLE.getOrDefault(rolUsuario, Set.of());
            Long plantelUsuario = obtenerPlantelUsuario(usuario);
            Long plantelPersona = persona.getPlantel() != null ? persona.getPlantel().getId() : null;
            acceso = permitidos.contains(persona.getRol())
                    && plantelUsuario != null
                    && plantelUsuario.equals(plantelPersona);
        }
        if (!acceso) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN,
                    "No tienes permiso para cambiar la contraseña de esta persona.");
        }

        String password = nuevaPassword == null ? "" : nuevaPassword.trim();
        if (!PASSWORD_SEGURA.matcher(password).matches()) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST,
                    "La contraseña debe tener al menos 8 caracteres, mayúsculas, minúsculas, números y caracteres especiales.");
        }

        User cuenta = userRepository.findByPersonaId(personaId)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND,
                        "La persona no tiene una cuenta de acceso."));
        cuenta.setPassword(passwordEncoder.encode(password));
        userRepository.save(cuenta);
    }

    @Value("${app.security.default-password:Cambiar123!}")
    private String defaultPassword;

    @Override
    @Transactional
    public PersonaResponseDTO savePersona(PersonaRequestDTO dto) {
        if (dto.getId() == null || dto.getId().isBlank())
            throw new IllegalArgumentException("El id es obligatorio");
        String id = dto.getId().trim();
        if (personaRepository.existsById(id))
            throw new IllegalArgumentException("Ya existe una persona con ese Id: " + id);

        if (dto.getNombre() == null || dto.getNombre().isBlank())
            throw new IllegalArgumentException("El nombre es obligatorio");

        if (dto.getApellidoPaterno() == null || dto.getApellidoPaterno().isBlank())
            throw new IllegalArgumentException("El apellido paterno es obligatorio");

        if (dto.getCalle() == null || dto.getCalle().isBlank())
            throw new IllegalArgumentException("La calle donde reside es obligatorio");

        if (dto.getColonia() == null || dto.getColonia().isBlank())
            throw new IllegalArgumentException("La colonia donde reside es obligatorio");

        if (dto.getMunicipio() == null || dto.getMunicipio().isBlank())
            throw new IllegalArgumentException("El municipio donde reside es obligatorio");

        if (dto.getEstado() == null || dto.getEstado().isBlank())
            throw new IllegalArgumentException("El estado donde reside es obligatorio");

        if (dto.getCodigoPostal() == null || dto.getCodigoPostal().isBlank())
            throw new IllegalArgumentException("El codigo postal de donde reside es obligatorio");

        if (dto.getNumeroTelefono() == null || dto.getNumeroTelefono().isBlank())
            throw new IllegalArgumentException("El numero telefónico es obligatorio");

        if (dto.getEmail() == null || dto.getEmail().isBlank())
            throw new IllegalArgumentException("El email es obligatorio");
        String email = dto.getEmail().trim();
        if (personaRepository.existsByEmailIgnoreCase(email))
            throw new IllegalArgumentException("Ya existe una persona con ese email: " + email);

        if (dto.getRol() == null)
            throw new IllegalArgumentException("El rol es obligatorio");

        if (dto.getPlantelId() == null)
            throw new IllegalArgumentException("El plantel es obligatorio");
        Plantel plantel = plantelRepository.findById(dto.getPlantelId())
                .orElseThrow(
                        () -> new EntityNotFoundException("Plantel no encontrado con el id: " + dto.getPlantelId()));

        // String requestedUsername = dto.getUsername() == null ? "" :
        // dto.getUsername().trim();
        // String username = requestedUsername.isBlank() ?
        // generateUniqueUsernameFromEmail(email) : requestedUsername;
        String username = generateUniqueUsernameFromEmail(email);
        if (userRepository.existsByUsernameIgnoreCase(username))
            throw new IllegalArgumentException("Ya existe un usuario con ese username: " + username);

        // Persona persona = new Persona();

        Persona persona = crearInstanciaPorRol(dto);
        persona.setId(id);
        persona.setNombre(dto.getNombre().trim());
        persona.setApellidoPaterno(dto.getApellidoPaterno().trim());
        persona.setApellidoMaterno(dto.getApellidoMaterno() != null && !dto.getApellidoMaterno().isBlank()
                                    ? dto.getApellidoMaterno().trim() : dto.getApellidoPaterno().trim());
        persona.setCalle(dto.getCalle().trim());
        persona.setColonia(dto.getColonia().trim());
        persona.setMunicipio(dto.getMunicipio().trim());
        persona.setEstado(dto.getEstado().trim());
        persona.setCodigoPostal(dto.getCodigoPostal().trim());
        persona.setNumeroTelefono(dto.getNumeroTelefono().trim());
        persona.setEmail(email);
        persona.setRol(dto.getRol());
        persona.setActivo(true);
        persona.setPlantel(plantel);
        String rawPassword = ROLES_CON_PASSWORD_PERSONAL.contains(dto.getRol())
                ? dto.getPassword()
                : defaultPassword;

        if (ROLES_CON_PASSWORD_PERSONAL.contains(dto.getRol())) {
            if (rawPassword == null || rawPassword.isBlank()) {
                throw new IllegalArgumentException("La contraseña es obligatoria para este rol");
            }
        }

        persona = personaRepository.save(persona);

        User user = new User();
        user.setUsername(username);

        user.setPassword(passwordEncoder.encode(rawPassword));
        user.setReestablecimiento(false);
        user.setPersona(persona);
        userRepository.save(user);

        PersonaResponseDTO resultado = Mapper.toDTO(persona);
        resultado.setUsername(username);
        return resultado;
    }

    @Override
    @Transactional
    public PersonaResponseDTO updatePersona(String personaId, PersonaRequestDTO dto) {
        Persona persona = personaRepository.findById(personaId)
                .orElseThrow(() -> new EntityNotFoundException("Persona no encontrada con el id: " + personaId));

        if (dto.getNombre() != null)
            persona.setNombre(dto.getNombre().trim());
        if (dto.getApellidoPaterno() != null)
            persona.setApellidoPaterno(dto.getApellidoPaterno().trim());
        if (dto.getApellidoMaterno() != null)
            persona.setApellidoMaterno(limpiar(dto.getApellidoMaterno()));

        if (dto.getCalle() != null)
            persona.setCalle(limpiar(dto.getCalle()));

        if (dto.getColonia() != null)
            persona.setColonia(limpiar(dto.getColonia()));

        if (dto.getMunicipio() != null)
            persona.setMunicipio(limpiar(dto.getMunicipio()));

        if (dto.getEstado() != null)
            persona.setEstado(limpiar(dto.getEstado()));

        if (dto.getCodigoPostal() != null)
            persona.setCodigoPostal(limpiar(dto.getCodigoPostal()));

        if (dto.getNumeroTelefono() != null)
            persona.setNumeroTelefono(limpiar(dto.getNumeroTelefono()));

        if (persona instanceof Docente docente) {
            if (dto.getCarrera() != null)
                docente.setCarrera(limpiar(dto.getCarrera()));

            if (dto.getTituloEdu() != null)
                docente.setTituloEdu(limpiar(dto.getTituloEdu()));
        }
        if (persona instanceof Alumno alumno) {
            if (dto.getNombreTutor() != null)
                alumno.setNombreTutor(limpiar(dto.getNombreTutor()));

            if (dto.getNumeroTutor() != null)
                alumno.setNumeroTutor(limpiar(dto.getNumeroTutor()));

            if (dto.getFechaIngreso() != null)
                alumno.setFechaIngreso(dto.getFechaIngreso());
        }

        if (dto.getEmail() != null) {
            String email = dto.getEmail().trim();
            if (personaRepository.existsByEmailIgnoreCaseAndIdNot(email, personaId))
                throw new IllegalArgumentException("Ya existe una persona con ese email: " + email);
            persona.setEmail(email);
        }

        if (dto.getRol() != null)
            persona.setRol(dto.getRol());
        if (dto.getActivo() != null)
            persona.setActivo(dto.getActivo());

        if (dto.getPlantelId() != null) {
            Plantel plantel = plantelRepository.findById(dto.getPlantelId())
                    .orElseThrow(
                            () -> new EntityNotFoundException("No existe un plantel con el id: " + dto.getPlantelId()));
            persona.setPlantel(plantel);
        }
        // username NO se actualiza aquí — es un cambio de cuenta, no de datos de
        // persona

        persona = personaRepository.save(persona);

        // Docentes y coordinadores sembrados sin fila en "docentes" se cargan como
        // Persona simple y la carrera y el título se perderían; se crea la fila.
        Roles rolFinal = persona.getRol();
        boolean traeDatosDocente = dto.getCarrera() != null || dto.getTituloEdu() != null;
        if (traeDatosDocente
                && !(persona instanceof Docente)
                && !(persona instanceof Alumno)
                && (rolFinal == Roles.DOCENTE || rolFinal == Roles.COORDINADOR)) {
            entityManager.flush();
            entityManager.createNativeQuery("""
                    INSERT INTO docentes (id, carrera, titulo_edu)
                    VALUES (:id, :carrera, :titulo)
                    ON CONFLICT (id) DO UPDATE
                    SET carrera = EXCLUDED.carrera, titulo_edu = EXCLUDED.titulo_edu
                    """)
                    .setParameter("id", personaId)
                    .setParameter("carrera", limpiar(dto.getCarrera()))
                    .setParameter("titulo", limpiar(dto.getTituloEdu()))
                    .executeUpdate();
            entityManager.clear();
            persona = personaRepository.findById(personaId)
                    .orElseThrow(() -> new EntityNotFoundException("Persona no encontrada con el id: " + personaId));
        }

        PersonaResponseDTO resultado = Mapper.toDTO(persona);
        userRepository.findByPersonaId(personaId).ifPresent(u -> resultado.setUsername(u.getUsername()));
        return resultado;
    }

    private Persona crearInstanciaPorRol(PersonaRequestDTO dto) {
        return switch (dto.getRol()) {
            case Roles.DOCENTE, Roles.COORDINADOR -> {
                Docente docente = new Docente();
                docente.setCarrera(limpiar(dto.getCarrera()));
                docente.setTituloEdu(limpiar(dto.getTituloEdu()));
                yield docente;
            }
            case Roles.ALUMNO -> {
                Alumno alumno = new Alumno();
                alumno.setNombreTutor(limpiar(dto.getNombreTutor()));
                alumno.setNumeroTutor(limpiar(dto.getNumeroTutor()));
                alumno.setPromedio((float) 0);
                if (dto.getFechaIngreso() != null)
                    alumno.setFechaIngreso(dto.getFechaIngreso());
                yield alumno;
            }
            default -> new Persona(); // DIRECTOR_PLANTEL, etc.
        };
    }

    private String limpiar(String s) {
        return (s == null || s.isBlank()) ? null : s.trim();
    }

    @Override
    @Transactional
    public void deletePersona(String personaId) {
        Persona persona = personaRepository.findById(personaId)
                .orElseThrow(() -> new EntityNotFoundException("Persona no encontrada con el id: " + personaId));
        userRepository.findByPersonaId(personaId).ifPresent(userRepository::delete);
        personaRepository.delete(persona);
    }

    @Override
    @Transactional(readOnly = true)
    public List<PersonaResponseDTO> findAll() {
        return personaRepository.findAll().stream().map(this::toDTOConUsername).toList();
    }

    @Override
    @Transactional(readOnly = true)
    public List<PersonaResponseDTO> findAll(User usuario) {
        Roles rol = RolAutorizacion.obtenerRol(usuario);
        if (rol == Roles.DIRECTOR_PLANTEL || rol == Roles.COORDINADOR
                || rol == Roles.DOCENTE || rol == Roles.ALUMNO) {
            Long plantelId = obtenerPlantelUsuario(usuario);
            if (plantelId == null) {
                return List.of();
            }
            return personaRepository.findByPlantelId(plantelId)
                    .stream()
                    .map(this::toDTOConUsername)
                    .toList();
        }
        return findAll();
    }

    @Override
    @Transactional(readOnly = true)
    public PersonaResponseDTO getAuthenticatedPersona(User usuario) {
        if (usuario == null || usuario.getPersona() == null) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "No se pudo identificar al usuario autenticado.");
        }
        return toDTOConUsername(usuario.getPersona());
    }

    @Override
    @Transactional(readOnly = true)
    public List<PersonaDatosCompletosResponseDTO> findAllDatos() {
        return personaRepository.findAll().stream().map(Mapper::todoPersonaDTO).toList();
    }

    public List<PersonaResponseDTO> findAllByPlantelIdAndRolAndStatus(long plantelid, Roles rol, Boolean activo) {
        if (activo != null) {
            return personaRepository.findByPlantelIdAndRolAndActivo(plantelid, rol, activo)
                    .stream()
                    .map(this::toDTOConUsername)
                    .toList();
        }
        return personaRepository.findByPlantelIdAndRol(plantelid, rol)
                .stream()
                .map(this::toDTOConUsername)
                .toList();
    }

    @Override
    @Transactional(readOnly = true)
    public List<PersonaResponseDTO> findAllByPlantelIdAndRolAndStatus(
            long plantelId,
            Roles rol,
            Boolean activo,
            User usuario) {
        Long plantelPermitido = resolverPlantelPermitido(plantelId, usuario);
        return findAllByPlantelIdAndRolAndStatus(plantelPermitido, rol, activo);
    }

    @Override
    @Transactional(readOnly = true)
    public PersonaDatosCompletosResponseDTO getDirectorPlantelByPlantelId(Long plantelId) {
        if (!plantelRepository.existsById(plantelId)) {
            throw new EntityNotFoundException("Plantel no encontrado con el id: " + plantelId);
        }

        Persona persona = personaRepository.findByPlantelIdAndRol(plantelId, Roles.DIRECTOR_PLANTEL)
                .stream()
                .findFirst()
                .orElseThrow(() -> new EntityNotFoundException(
                        "No existe un director de plantel para el plantel con id: " + plantelId));

        return Mapper.todoPersonaDTO(persona);
    }

    @Override
    @Transactional(readOnly = true)
    public PersonaResponseDTO getPersonaById(String personaId) {
        Persona persona = personaRepository.findById(personaId)
                .orElseThrow(() -> new EntityNotFoundException("Persona no encontrada con el id: " + personaId));
        return toDTOConUsername(persona);
    }

    @Override
    @Transactional(readOnly = true)
    public List<PersonaResponseDTO> findAllByPlantelId(Long plantelId) {
        if (!plantelRepository.existsById(plantelId))
            throw new EntityNotFoundException("Plantel no encontrado con el id: " + plantelId);
        return personaRepository.findByPlantelId(plantelId).stream().map(this::toDTOConUsername).toList();
    }

    @Override
    @Transactional(readOnly = true)
    public List<PersonaResponseDTO> findAllByPlantelId(Long plantelId, User usuario) {
        Long plantelPermitido = resolverPlantelPermitido(plantelId, usuario);
        return findAllByPlantelId(plantelPermitido);
    }

    @Override
    @Transactional(readOnly = true)
    public List<PersonaResponseDTO> findAllDocentesByPlantelId(Long plantelId) {
        if (!plantelRepository.existsById(plantelId)) {
            throw new EntityNotFoundException("Plantel no encontrado con el id: " + plantelId);
        }

        return personaRepository.findByPlantelId(plantelId)
                .stream()
                .filter(persona -> persona.getRol() == Roles.DOCENTE || persona.getRol() == Roles.COORDINADOR)
                .map(this::toDTOConUsername)
                .toList();
    }

    @Override
    @Transactional(readOnly = true)
    public List<PersonaResponseDTO> findAllByPlantelIdAndRol(Long plantelId, Roles rol) {
        if (!plantelRepository.existsById(plantelId)) {
            throw new EntityNotFoundException("Plantel no encontrado con el id: " + plantelId);
        }
        return personaRepository.findByPlantelIdAndRol(plantelId, rol)
                .stream()
                .map(this::toDTOConUsername)
                .toList();
    }

    @Override
    @Transactional(readOnly = true)
    public List<PersonaResponseDTO> findAllByRol(Roles rol) {
        return personaRepository.findByRol(rol).stream().map(this::toDTOConUsername).toList();
    }

    @Override
    @Transactional(readOnly = true)
    public List<PersonaResponseDTO> findAllByRol(Roles rol, User usuario) {
        Roles rolAutenticado = RolAutorizacion.obtenerRol(usuario);
        if (rolAutenticado == Roles.DIRECTOR_PLANTEL || rolAutenticado == Roles.COORDINADOR
                || rolAutenticado == Roles.DOCENTE || rolAutenticado == Roles.ALUMNO) {
            Long plantelId = obtenerPlantelUsuario(usuario);
            if (plantelId == null) {
                return List.of();
            }
            return personaRepository.findByPlantelIdAndRol(plantelId, rol)
                    .stream()
                    .map(this::toDTOConUsername)
                    .toList();
        }
        return findAllByRol(rol);
    }

    private PersonaResponseDTO toDTOConUsername(Persona persona) {
        PersonaResponseDTO dto = Mapper.toDTO(persona);
        userRepository.findByPersonaId(persona.getId()).ifPresent(u -> dto.setUsername(u.getUsername()));
        return dto;
    }

    private String generateUniqueUsernameFromEmail(String email) {
        String base = email.split("@")[0].trim().toLowerCase();
        String sanitized = base.replaceAll("[^a-z0-9._-]", "");
        String candidate = sanitized.isBlank() ? "usuario" : sanitized;

        int suffix = 1;
        while (userRepository.existsByUsernameIgnoreCase(candidate)) {
            candidate = sanitized + suffix;
            suffix++;
        }

        return candidate;
    }

    @Override
    @Transactional(readOnly = true)
    public Page<PersonaResponseDTO> findPaginatedPeople(Long plantelId, Collection<Roles> roles, Boolean activo,
            String search,
            Pageable pageable) {
        Page<Persona> personas;

        String searchNormalizado = search == null ? "" : search.trim();
        personas = personaRepository.findPaginatedPeople(plantelId, roles, activo, searchNormalizado, pageable);

        return personas.map(this::toDTOConUsername);
    }

    @Override
    @Transactional(readOnly = true)
    public Page<PersonaResponseDTO> findPaginatedPeople(
            Long plantelId,
            Collection<Roles> roles,
            Boolean activo,
            String search,
            Pageable pageable,
            User usuario) {
        Long plantelPermitido = resolverPlantelPermitido(plantelId, usuario);
        return findPaginatedPeople(plantelPermitido, roles, activo, search, pageable);
    }

}