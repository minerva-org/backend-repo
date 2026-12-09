
package com.minerva.api.service;

import java.time.LocalDate;
import java.time.ZoneId;
import java.util.List;

import org.springframework.boot.context.event.ApplicationReadyEvent;
import org.springframework.context.event.EventListener;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import com.minerva.api.model.Configuracion;
import com.minerva.api.model.Periodo;
import com.minerva.api.repository.ConfiguracionRepository;
import com.minerva.api.repository.PeriodoRepository;

import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;

@Component
@RequiredArgsConstructor
@Slf4j
public class PeriodoScheduler {

    private final PeriodoRepository periodoRepository;
    private final ConfiguracionRepository configuracionRepository;
    private final ConfiguracionService configuracionService;

    private static final ZoneId ZONA_HORARIA = ZoneId.of("America/Mazatlan");

    @EventListener(ApplicationReadyEvent.class)
    public void alIniciarAplicacion() {
        revisarPeriodoAutomatico();
    }

    @Scheduled(cron = "0 * * * * *", zone = "America/Mazatlan")
    public synchronized void revisarPeriodoAutomatico() {

        LocalDate hoy = LocalDate.now(ZONA_HORARIA);

        List<Periodo> periodosIniciados = periodoRepository
                .findByFechaInicioLessThanEqualOrderByFechaInicioDesc(hoy);

        Periodo periodoCorrespondiente = periodosIniciados.stream()
                .filter(periodo -> periodo.getFechaInicio() != null &&
                        periodo.getFechaFin() != null)
                .filter(periodo -> !periodo.getFechaFin().isBefore(hoy))
                .findFirst()
                .orElse(null);

        // Si no existe un periodo vigente, conservamos el actual.
        if (periodoCorrespondiente == null) {
            return;
        }

        Configuracion configuracionPeriodo = configuracionRepository
                .findById("PERIODO")
                .orElseThrow(() -> new IllegalStateException(
                        "No existe la configuración PERIODO"));

        // Evitar transiciones innecesarias.
        if (periodoCorrespondiente.getId()
                .equals(configuracionPeriodo.getValor())) {
            return;
        }

        // El servicio realiza la transición y guarda la configuración.
        configuracionService.cambiarPeriodoActual(
                periodoCorrespondiente.getId());

        log.info("Periodo académico cambiado automáticamente a: {} {}",
                periodoCorrespondiente.getDescripcion(),
                periodoCorrespondiente.getCurso());
    }
}
