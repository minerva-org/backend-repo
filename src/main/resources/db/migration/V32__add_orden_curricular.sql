-- Orden explícito de unidades y temas. Hasta ahora se ordenaban por UUID,
-- así que el número de unidad ("Unidad 2") no existía de forma confiable.

ALTER TABLE unidad ADD COLUMN IF NOT EXISTS orden INTEGER;
ALTER TABLE tema ADD COLUMN IF NOT EXISTS orden INTEGER;
ALTER TABLE unidad_grupo ADD COLUMN IF NOT EXISTS orden INTEGER;
ALTER TABLE tema_grupo ADD COLUMN IF NOT EXISTS orden INTEGER;

-- Materia: si el nombre trae el número ("Unidad 3 ...", "3.2 ..."), se respeta; si no, el id desempata.
WITH ranked AS (
    SELECT id,
           ROW_NUMBER() OVER (
               PARTITION BY id_materia
               ORDER BY (regexp_match(detalles, '^\s*unidad\s*(\d+)', 'i'))[1]::int NULLS LAST,
                        (regexp_match(detalles, '^\s*(\d+)'))[1]::int NULLS LAST,
                        id) AS rn
    FROM unidad
)
UPDATE unidad u SET orden = r.rn FROM ranked r WHERE u.id = r.id;

WITH ranked AS (
    SELECT id,
           ROW_NUMBER() OVER (
               PARTITION BY id_unidad
               ORDER BY (regexp_match(detalles, '^\s*(?:tema\s*)?\d+\.(\d+)', 'i'))[1]::int NULLS LAST,
                        (regexp_match(detalles, '^\s*tema\s*(\d+)', 'i'))[1]::int NULLS LAST,
                        id) AS rn
    FROM tema
)
UPDATE tema t SET orden = r.rn FROM ranked r WHERE t.id = r.id;

-- Grupo: hereda el orden de su unidad/tema de origen.
WITH ranked AS (
    SELECT ug.id,
           ROW_NUMBER() OVER (
               PARTITION BY ug.id_grupo
               ORDER BY u.orden NULLS LAST,
                        (regexp_match(ug.nombre, '^\s*unidad\s*(\d+)', 'i'))[1]::int NULLS LAST,
                        ug.id) AS rn
    FROM unidad_grupo ug
    LEFT JOIN unidad u ON u.id = ug.id_unidad_origen
)
UPDATE unidad_grupo ug SET orden = r.rn FROM ranked r WHERE ug.id = r.id;

WITH ranked AS (
    SELECT tg.id,
           ROW_NUMBER() OVER (
               PARTITION BY tg.id_unidad_grupo
               ORDER BY t.orden NULLS LAST,
                        tg.id) AS rn
    FROM tema_grupo tg
    LEFT JOIN tema t ON t.id = tg.id_tema_origen
)
UPDATE tema_grupo tg SET orden = r.rn FROM ranked r WHERE tg.id = r.id;
