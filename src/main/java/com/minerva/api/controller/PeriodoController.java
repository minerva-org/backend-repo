package com.minerva.api.controller;

import java.util.List;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.bind.annotation.RequestBody;

import com.minerva.api.dto.PeriodoRequestDTO;
import com.minerva.api.dto.PeriodoDTO;
import com.minerva.api.service.PeriodoService;

import lombok.RequiredArgsConstructor;

@RestController
@RequiredArgsConstructor
@RequestMapping("/api/periodo")
public class PeriodoController {
    private final PeriodoService periodoService;

    @GetMapping
    public ResponseEntity<List<PeriodoDTO>> getAllPeriodos() {
        return ResponseEntity.ok(periodoService.findAll());
    }

    @PostMapping
    public ResponseEntity<PeriodoDTO> savePeriodo(@RequestBody PeriodoRequestDTO request) {
        PeriodoDTO nvoPeriodo = periodoService.nuevoPeriodo(request);
        return ResponseEntity.status(HttpStatus.CREATED).body(nvoPeriodo);
    }

    @PutMapping("/{id}/fechas")
    public ResponseEntity<PeriodoDTO> actualizarFechasPeriodo(
            @PathVariable String id,
            @RequestBody PeriodoRequestDTO request) {
        PeriodoDTO updatedPeriodo = periodoService.actualizarFechasPeriodo(id, request.fechaInicio(),
                request.fechaFin());
        return ResponseEntity.ok(updatedPeriodo);
    }

    @DeleteMapping("/{id}")
    public ResponseEntity<Void> eliminarPeriodo(@PathVariable String id) {
        periodoService.eliminarPeriodo(id);
        return ResponseEntity.noContent().build();
    }
}
