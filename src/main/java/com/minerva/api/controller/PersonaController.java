package com.minerva.api.controller;

import java.util.Collection;
import java.util.List;

import org.springframework.data.domain.Sort;
import org.springframework.data.domain.PageRequest;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import com.minerva.api.dto.CambioPasswordAdminRequestDTO;
import com.minerva.api.dto.PersonaDatosCompletosResponseDTO;
import com.minerva.api.dto.PersonaRequestDTO;
import com.minerva.api.dto.PersonaResponseDTO;
import com.minerva.api.User.Roles;
import com.minerva.api.service.PersonaService;
import lombok.RequiredArgsConstructor;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import com.minerva.api.User.User;
import org.springframework.security.core.annotation.AuthenticationPrincipal;

@RestController
@RequestMapping("/api/personas")
@RequiredArgsConstructor
public class PersonaController {

    private final PersonaService personaService;

    @GetMapping
    public ResponseEntity<List<PersonaResponseDTO>> getAll(
            @AuthenticationPrincipal User usuario) {
        return ResponseEntity.ok(personaService.findAll(usuario));
    }

    @GetMapping("/me")
    public ResponseEntity<PersonaResponseDTO> getAuthenticatedPersona(
            @AuthenticationPrincipal User usuario) {
        return ResponseEntity.ok(personaService.getAuthenticatedPersona(usuario));
    }

    @GetMapping("/detalles")
    public ResponseEntity<List<PersonaDatosCompletosResponseDTO>> getAllDatos() {
        return ResponseEntity.ok(personaService.findAllDatos());
    }

    @GetMapping(params = "plantelId")
    public ResponseEntity<List<PersonaResponseDTO>> getByPlantel(
            @RequestParam Long plantelId,
            @AuthenticationPrincipal User usuario) {
        return ResponseEntity.ok(personaService.findAllByPlantelId(plantelId, usuario));
    }

    // @GetMapping(params = {"plantelId", "rol=DOCENTE"})
    // public ResponseEntity<List<PersonaDTO>> getDocentesByPlantel(@RequestParam
    // Long plantelId) {
    // return
    // ResponseEntity.ok(personaService.findAllDocentesByPlantelId(plantelId));
    // }

    // @GetMapping(params = {"plantelId", "rol=ALUMNO"})
    // public ResponseEntity<List<PersonaDTO>> getAlumnosByPlantel(@RequestParam
    // Long plantelId) {
    // return ResponseEntity.ok(personaService.findAllByPlantelIdAndRol(plantelId,
    // Roles.ALUMNO));
    // }

    @GetMapping(params = { "plantelId", "rol" })
    public ResponseEntity<List<PersonaResponseDTO>> getAlumnosActivosByPlantel(
            @RequestParam Long plantelId, @RequestParam Roles rol, @RequestParam(required = false) Boolean activo,
            @AuthenticationPrincipal User usuario) {
        return ResponseEntity.ok(
                personaService.findAllByPlantelIdAndRolAndStatus(plantelId, rol, activo, usuario));
    }

    @GetMapping(params = "rol")
    public ResponseEntity<List<PersonaResponseDTO>> getByRol(
            @RequestParam Roles rol,
            @AuthenticationPrincipal User usuario) {
        return ResponseEntity.ok(personaService.findAllByRol(rol, usuario));
    }

    @GetMapping("/plantel/{plantelId}/director")
    public ResponseEntity<PersonaDatosCompletosResponseDTO> getDirectorByPlantel(@PathVariable Long plantelId) {
        return ResponseEntity.ok(personaService.getDirectorPlantelByPlantelId(plantelId));
    }

    @GetMapping("/{personaId}")
    public ResponseEntity<PersonaResponseDTO> getById(@PathVariable String personaId) {
        return ResponseEntity.ok(personaService.getPersonaById(personaId));
    }

    @GetMapping(value = "/paginados", params = { "plantelId", "roles" })
    public ResponseEntity<Page<PersonaResponseDTO>> getPersonasPaginadas(@RequestParam Long plantelId,
            @RequestParam Collection<Roles> roles, @RequestParam(required = false) Boolean activo,
            @RequestParam(required = false) String search, @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "10") int size,
            @AuthenticationPrincipal User usuario) {
        if (page < 0 || size < 1 || size > 100) {
            throw new IllegalArgumentException("Parametros de paginacion invalidos");
        }

        Pageable pageable = PageRequest.of(page, size, Sort.by("nombre").ascending());

        return ResponseEntity
                .ok(personaService.findPaginatedPeople(plantelId, roles, activo, search, pageable, usuario));
    }

    @PostMapping
    public ResponseEntity<PersonaResponseDTO> save(@RequestBody PersonaRequestDTO dto) {
        return ResponseEntity.status(HttpStatus.CREATED).body(personaService.savePersona(dto));
    }

    @PatchMapping("/{personaId}")
    public ResponseEntity<PersonaResponseDTO> update(@PathVariable String personaId,
            @RequestBody PersonaRequestDTO dto) {
        return ResponseEntity.ok(personaService.updatePersona(personaId, dto));
    }

    @PutMapping("/{personaId}/password")
    public ResponseEntity<Void> cambiarPassword(@PathVariable String personaId,
            @RequestBody CambioPasswordAdminRequestDTO request,
            @AuthenticationPrincipal User usuario) {
        personaService.cambiarPassword(personaId, request.getPassword(), usuario);
        return ResponseEntity.noContent().build();
    }

    @DeleteMapping("/{personaId}")
    public ResponseEntity<Void> delete(@PathVariable String personaId) {
        personaService.deletePersona(personaId);
        return ResponseEntity.noContent().build();
    }
}