CREATE EXTENSION IF NOT EXISTS vector;

CREATE TABLE conocimiento_grupo (
    id               VARCHAR(128) PRIMARY KEY,
    id_grupo         VARCHAR(255) NOT NULL,
    id_documento     VARCHAR(128) NOT NULL,
    indice_fragmento INTEGER NOT NULL,
    texto            TEXT NOT NULL,
    embedding        VECTOR(768) NOT NULL,
    modelo_embedding VARCHAR(100) NOT NULL,
    creado_en        TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_conocimiento_grupo_grupo
        FOREIGN KEY (id_grupo) REFERENCES grupo(id) ON DELETE CASCADE,
    CONSTRAINT fk_conocimiento_grupo_documento
        FOREIGN KEY (id_documento) REFERENCES documentos(id) ON DELETE CASCADE,
    CONSTRAINT uq_conocimiento_grupo_documento_fragmento
        UNIQUE (id_grupo, id_documento, indice_fragmento)
);

CREATE INDEX idx_conocimiento_grupo_grupo ON conocimiento_grupo (id_grupo);
CREATE INDEX idx_conocimiento_grupo_documento ON conocimiento_grupo (id_documento);
CREATE INDEX idx_conocimiento_grupo_embedding
    ON conocimiento_grupo USING hnsw (embedding vector_cosine_ops);
