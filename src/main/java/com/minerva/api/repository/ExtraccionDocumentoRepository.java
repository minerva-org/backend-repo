package com.minerva.api.repository;

import java.util.Optional;

import org.springframework.data.jpa.repository.JpaRepository;

import com.minerva.api.model.ExtraccionDocumento;
import com.minerva.api.model.ExtraccionDocumentoId;

public interface ExtraccionDocumentoRepository
        extends JpaRepository<ExtraccionDocumento, ExtraccionDocumentoId> {
    Optional<ExtraccionDocumento> findById(ExtraccionDocumentoId id);
}
