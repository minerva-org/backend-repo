CREATE OR REPLACE FUNCTION generar_correo_unico(
    p_nombre     text,
    p_ap_paterno text,
    p_ap_materno text DEFAULT NULL,
    p_dominio    text DEFAULT 'chapala.edu.mx'
) RETURNS text AS $$
DECLARE
    v_correo   text;
    v_contador integer := 0;
    v_base     text;
BEGIN
    -- Normalizar: minúsculas y sin espacios (opcional: quitar acentos con unaccent())
    v_base := lower(replace(trim(p_nombre), ' ', '')) || '.' 
            || lower(replace(trim(p_ap_paterno), ' ', ''));

    LOOP
        IF v_contador = 0 THEN
            -- Caso base: nombre.apaterno o nombre.apaterno.inicial_materno
            IF p_ap_materno IS NOT NULL AND trim(p_ap_materno) <> '' THEN
                v_correo := v_base || '.' || lower(substr(trim(p_ap_materno), 1, 1)) 
                            || '@' || p_dominio;
            ELSE
                v_correo := v_base || '@' || p_dominio;
            END IF;
        ELSE
            -- Sufijo numérico si sigue ocupado (.1, .2, ...)
            v_correo := v_base || '.' || v_contador || '@' || p_dominio;
        END IF;

        -- Verificar unicidad en la tabla
        IF NOT EXISTS (SELECT 1 FROM personas WHERE email = v_correo) THEN
            RETURN v_correo;
        END IF;

        v_contador := v_contador + 1;
    END LOOP;
END;
$$ LANGUAGE plpgsql;

DO $$
DECLARE
    r RECORD;
BEGIN
    FOR r IN 
        SELECT id, nombre, apellido_paterno, apellido_materno 
        FROM personas 
        ORDER BY id
    LOOP
        UPDATE personas 
        SET email = generar_correo_unico(r.nombre, r.apellido_paterno, r.apellido_materno)
        WHERE id = r.id;
    END LOOP;
END $$;

UPDATE personas p SET email = lower(p.nombre) || '.general@chapala.edu.mx' WHERE p.id = 'DIRECTOR-GENERAL-DEFAULT';

UPDATE personas p SET email = lower(p.nombre) || '.plantel@chapala.edu.mx' WHERE p.id = 'DIRECTOR-PLANTEL-DEFAULT';

UPDATE personas p SET email = lower(p.nombre) || '@chapala.edu.mx' WHERE p.id = 'COORDINADOR-DEFAULT';