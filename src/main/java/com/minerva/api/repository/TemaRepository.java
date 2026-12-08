package com.minerva.api.repository;

import java.util.List;
import java.util.Optional;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import com.minerva.api.model.Tema;

public interface TemaRepository extends JpaRepository<Tema, String> {

    List<Tema> findByUnidadIdOrderByOrdenAscIdAsc(String unidadId);

    @Query("select coalesce(max(t.orden), 0) from Tema t where t.unidad.id = :unidadId")
    int maxOrdenByUnidadId(@Param("unidadId") String unidadId);

    Optional<Tema> findFirstByNombreIgnoreCaseAndUnidadId(
            String nombre, String unidadId);

    boolean existsByNombreIgnoreCaseAndUnidadId(String nombre, String unidadId);

    boolean existsByNombreIgnoreCaseAndUnidadIdAndIdNot(String nombre, String unidadId, String id);

    @Modifying
    @Query(value = """
        UPDATE tema
        SET activo = :activo
        WHERE id_unidad IN (SELECT id FROM unidad WHERE id_materia = :idMateria)
        """, nativeQuery = true)
    void cambiarEstadoPorMateria(@Param("idMateria") String idMateria, @Param("activo") boolean activo);
}