ALTER TABLE extraccion_documento
    ALTER COLUMN checksum_sha256 TYPE VARCHAR(64)
    USING checksum_sha256::VARCHAR(64);
