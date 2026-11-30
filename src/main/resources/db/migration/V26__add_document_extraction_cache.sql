CREATE TABLE extraccion_documento (
    checksum_sha256 CHAR(64) NOT NULL,
    tipo_proceso     VARCHAR(40) NOT NULL,
    prompt_version   VARCHAR(40) NOT NULL,
    modelo           VARCHAR(100),
    resultado_json   JSONB NOT NULL,
    caracter_count   INTEGER NOT NULL DEFAULT 0,
    creado_en        TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    actualizado_en   TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT pk_extraccion_documento
        PRIMARY KEY (checksum_sha256, tipo_proceso, prompt_version)
);

CREATE INDEX idx_extraccion_documento_lookup
    ON extraccion_documento (checksum_sha256, tipo_proceso, prompt_version);
