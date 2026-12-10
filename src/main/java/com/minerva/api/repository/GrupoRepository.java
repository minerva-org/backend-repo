package com.minerva.api.repository;

import java.util.List;
import java.util.Optional;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import com.minerva.api.model.Grupo;
import com.minerva.api.model.Periodo;

public interface GrupoRepository extends JpaRepository<Grupo, String> {

    boolean existsByClaveGrupoIgnoreCase(String claveGrupo);

    boolean existsByPeriodo_Id(String periodoId);

    boolean existsByClaveGrupoIgnoreCaseAndIdNot(String claveGrupo, String id);

    List<Grupo> findByDocenteId(String docenteId);

    List<Grupo> findByPlantelId(Long plantelId);

    List<Grupo> findByAlumnos_Id(String alumnoId);

    boolean existsByIdAndAlumnos_Id(String grupoId, String alumnoId);

    @Modifying(clearAutomatically = true, flushAutomatically = true)
    @Query("""
        UPDATE Grupo g
        SET g.activo = false
        WHERE g.periodo.id = :periodoId
        AND g.activo = true
    """)
    int desactivarActivosPorPeriodoId(@Param("periodoId") String periodoId);

    /**
     * Bloquea la fila del grupo hasta el fin de la transacción. Serializa los
     * reemplazos del currículo: dos guardados simultáneos con unidades nuevas
     * dejaban ambas copias activas (unidades duplicadas e intercaladas).
     */
    @Query(value = "SELECT id FROM grupo WHERE id = :id FOR UPDATE", nativeQuery = true)
    Optional<String> lockById(@Param("id") String id);

    @Query("SELECT g FROM Grupo g WHERE g.id = :identifier OR LOWER(g.claveGrupo) = LOWER(:identifier)")
    Optional<Grupo> findByIdOrClaveGrupo(@Param("identifier") String identifier);
}