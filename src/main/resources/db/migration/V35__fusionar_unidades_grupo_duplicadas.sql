-- Dos guardados simultáneos del currículo de un grupo dejaban activas las dos
-- copias de cada unidad nueva ("Unidad 1 · X", "Unidad 2 · X", ...). El servicio
-- ya bloquea el grupo al guardar; esto fusiona los duplicados existentes.
--
-- Por grupo, entre unidades activas con el mismo nombre se conserva la primera
-- (orden, id). De cada copia se mueven a la conservada los temas que no tiene,
-- los subtemas que faltan en los temas comunes y los contenidos que no estén ya.
-- Después la copia se desactiva y se renumeran las unidades activas.

CREATE TEMP TABLE tmp_unidad_dup ON COMMIT DROP AS
SELECT ug.id AS dup_id, keep.id AS keep_id
FROM unidad_grupo ug
JOIN LATERAL (
    SELECT k.id
    FROM unidad_grupo k
    WHERE k.id_grupo = ug.id_grupo
      AND k.activo
      AND lower(btrim(k.nombre)) = lower(btrim(ug.nombre))
    ORDER BY k.orden NULLS LAST, k.id
    LIMIT 1
) keep ON keep.id <> ug.id
WHERE ug.activo;

-- 1. Contenidos de subtemas que existen en ambas copias (mismo tema y subtema).
CREATE TEMP TABLE tmp_concepto_par ON COMMIT DROP AS
SELECT cd.id AS dup_id, ck.id AS keep_id
FROM tmp_unidad_dup d
JOIN tema_grupo td ON td.id_unidad_grupo = d.dup_id AND td.activo
JOIN concepto_grupo cd ON cd.id_tema_grupo = td.id AND cd.activo
JOIN LATERAL (
    SELECT tk.id
    FROM tema_grupo tk
    WHERE tk.id_unidad_grupo = d.keep_id
      AND tk.activo
      AND lower(btrim(tk.nombre)) = lower(btrim(td.nombre))
    ORDER BY tk.orden NULLS LAST, tk.id
    LIMIT 1
) tk ON true
JOIN LATERAL (
    SELECT c.id
    FROM concepto_grupo c
    WHERE c.id_tema_grupo = tk.id
      AND c.activo
      AND lower(btrim(c.nombre)) = lower(btrim(cd.nombre))
    ORDER BY c.id
    LIMIT 1
) ck ON true;

UPDATE contenido_grupo cg
SET id_concepto_grupo = p.keep_id
FROM tmp_concepto_par p
WHERE cg.id_concepto_grupo = p.dup_id
  AND NOT EXISTS (
      SELECT 1 FROM contenido_grupo e
      WHERE e.id_concepto_grupo = p.keep_id
        AND e.descripcion = cg.descripcion);

-- 2. Subtemas de temas comunes que faltan en la copia conservada.
UPDATE concepto_grupo cd
SET id_tema_grupo = par.keep_tema
FROM (
    SELECT cd2.id AS concepto_id, tk.id AS keep_tema
    FROM tmp_unidad_dup d
    JOIN tema_grupo td ON td.id_unidad_grupo = d.dup_id AND td.activo
    JOIN concepto_grupo cd2 ON cd2.id_tema_grupo = td.id AND cd2.activo
    JOIN LATERAL (
        SELECT t.id
        FROM tema_grupo t
        WHERE t.id_unidad_grupo = d.keep_id
          AND t.activo
          AND lower(btrim(t.nombre)) = lower(btrim(td.nombre))
        ORDER BY t.orden NULLS LAST, t.id
        LIMIT 1
    ) tk ON true
    WHERE NOT EXISTS (SELECT 1 FROM tmp_concepto_par p WHERE p.dup_id = cd2.id)
) par
WHERE cd.id = par.concepto_id;

-- 3. Temas que solo existen en la copia: pasan completos a la conservada.
UPDATE tema_grupo t
SET id_unidad_grupo = m.keep_id,
    orden = m.nuevo_orden
FROM (
    SELECT td.id AS tema_id,
           d.keep_id,
           COALESCE((SELECT max(x.orden) FROM tema_grupo x
                     WHERE x.id_unidad_grupo = d.keep_id), 0)
               + row_number() OVER (PARTITION BY d.keep_id
                                    ORDER BY ud.orden NULLS LAST, td.orden NULLS LAST, td.id)
               AS nuevo_orden
    FROM tmp_unidad_dup d
    JOIN unidad_grupo ud ON ud.id = d.dup_id
    JOIN tema_grupo td ON td.id_unidad_grupo = d.dup_id AND td.activo
    WHERE NOT EXISTS (
        SELECT 1 FROM tema_grupo tk
        WHERE tk.id_unidad_grupo = d.keep_id
          AND tk.activo
          AND lower(btrim(tk.nombre)) = lower(btrim(td.nombre)))
) m
WHERE t.id = m.tema_id;

-- 4. Se desactiva la copia (lo que quedó en ella ya está en la conservada).
UPDATE unidad_grupo ug
SET activo = false
FROM tmp_unidad_dup d
WHERE ug.id = d.dup_id;

-- 5. Numeración continua de las unidades activas de los grupos afectados.
UPDATE unidad_grupo ug
SET orden = n.nuevo
FROM (
    SELECT u.id, row_number() OVER (PARTITION BY u.id_grupo ORDER BY u.orden NULLS LAST, u.id) AS nuevo
    FROM unidad_grupo u
    WHERE u.activo
      AND u.id_grupo IN (SELECT DISTINCT g.id_grupo
                         FROM unidad_grupo g
                         JOIN tmp_unidad_dup d ON d.keep_id = g.id)
) n
WHERE ug.id = n.id;
