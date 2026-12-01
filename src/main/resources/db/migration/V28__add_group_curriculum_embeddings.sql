CREATE TABLE conocimiento_curriculo_grupo (
    id_grupo         VARCHAR(255) NOT NULL,
    hash_texto       CHAR(64) NOT NULL,
    texto            TEXT NOT NULL,
    embedding        VECTOR(768) NOT NULL,
    modelo_embedding VARCHAR(100) NOT NULL,
    creado_en        TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT pk_conocimiento_curriculo_grupo
        PRIMARY KEY (id_grupo, hash_texto),
    CONSTRAINT fk_conocimiento_curriculo_grupo_grupo
        FOREIGN KEY (id_grupo) REFERENCES grupo(id) ON DELETE CASCADE
);
