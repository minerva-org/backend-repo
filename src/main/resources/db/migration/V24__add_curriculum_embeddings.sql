CREATE TABLE conocimiento_materia (
    id               VARCHAR(128) PRIMARY KEY,
    id_materia       VARCHAR(255) NOT NULL,
    id_documento     VARCHAR(128),
    tipo_nodo        VARCHAR(20) NOT NULL,
    id_nodo          VARCHAR(255) NOT NULL,
    ruta             TEXT NOT NULL,
    texto            TEXT NOT NULL,
    embedding        VECTOR(768) NOT NULL,
    modelo_embedding VARCHAR(100) NOT NULL,
    creado_en        TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_conocimiento_materia_materia
        FOREIGN KEY (id_materia) REFERENCES materia(id) ON DELETE CASCADE,
    CONSTRAINT fk_conocimiento_materia_documento
        FOREIGN KEY (id_documento) REFERENCES documentos(id) ON DELETE CASCADE,
    CONSTRAINT uq_conocimiento_materia_nodo
        UNIQUE (id_materia, id_nodo)
);

CREATE INDEX idx_conocimiento_materia_materia
    ON conocimiento_materia (id_materia);
CREATE INDEX idx_conocimiento_materia_documento
    ON conocimiento_materia (id_documento);
CREATE INDEX idx_conocimiento_materia_embedding
    ON conocimiento_materia USING hnsw (embedding vector_cosine_ops);
