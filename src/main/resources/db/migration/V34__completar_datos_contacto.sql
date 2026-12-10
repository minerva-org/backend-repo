-- Completa los datos de contacto que los formularios de edición exigen.
--
-- V33 dejó a los alumnos nuevos sin apellido materno, teléfono ni domicilio, y a
-- varias personas sembradas con datos vacíos o inválidos (por ejemplo, teléfonos
-- de tutor como "TUTOR-10000015"). Sin ellos no se puede guardar ninguna edición.
-- Esta migración solo llena campos vacíos o inválidos; no sobrescribe datos válidos.

-- Segundo apellido real de los alumnos que agregó V33 (se identifican por su
-- usuario o su correo).
CREATE TEMP TABLE demo_maternos (username TEXT, materno TEXT) ON COMMIT DROP;
INSERT INTO demo_maternos VALUES
    ('manuel.amezola', 'Chaidez'),
    ('isaac.beltran', 'Beltrán'),
    ('irvin.carrillo', 'Beltran'),
    ('francisco.cazarez', 'Ibarra'),
    ('edgar.cervantes', 'Alfaro'),
    ('jose.cruz', 'Cebreros'),
    ('joel.ibarra', 'Ibarra'),
    ('martin.nevarez', 'Rivas'),
    ('alejandra.garcia', 'Sandoval');

UPDATE personas p
SET apellido_materno = m.materno
FROM demo_maternos m
WHERE p.rol = 'ALUMNO'
  AND coalesce(btrim(p.apellido_materno), '') = ''
  AND (lower(p.email) = m.username || '@chapala.edu.mx'
       OR p.id IN (SELECT u.id_persona FROM usuarios u WHERE lower(u.username) = m.username));

-- Docente de la demostración (ana.martinez).
CREATE TEMP TABLE demo_docente ON COMMIT DROP AS
SELECT p.id
FROM personas p
LEFT JOIN usuarios u ON u.id_persona = p.id
WHERE lower(p.email) = 'ana.martinez@chapala.edu.mx'
   OR (p.rol <> 'ALUMNO' AND lower(u.username) = 'ana.martinez');

-- Datos de contacto completos ------------------------------------------------
-- Los formularios de edición exigen teléfono, domicilio, apellido materno y, en
-- docentes, carrera y título. Se completan solo los campos vacíos o inválidos
-- con datos coherentes de la zona de Chapala (colonias reales de SEPOMEX).
CREATE TEMP TABLE demo_domicilios (n INT, cp TEXT, colonia TEXT) ON COMMIT DROP;
INSERT INTO demo_domicilios VALUES
    (1, '45900', 'Colinas del Lago'),
    (2, '45900', 'Las Pergolas'),
    (3, '45900', 'San Judas Tadeo'),
    (4, '45900', 'Brisas de Chapala'),
    (5, '45900', 'Tepehua'),
    (6, '45900', 'Chapala Haciendas'),
    (7, '45920', 'Ajijic Centro'),
    (8, '45920', 'La Floresta'),
    (9, '45925', 'La Pueblita'),
    (10, '45925', 'El Bajío'),
    (11, '45905', 'Los Coyotes'),
    (12, '45905', 'El Cuije');

CREATE TEMP TABLE demo_calles (n INT, calle TEXT) ON COMMIT DROP;
INSERT INTO demo_calles VALUES
    (1, 'Av. Francisco I. Madero'), (2, 'Hidalgo'), (3, 'Juárez'), (4, 'Morelos'),
    (5, 'Guadalupe Victoria'), (6, 'López Cotilla'), (7, 'Zaragoza'), (8, 'Degollado'),
    (9, 'Constitución'), (10, 'Niños Héroes'), (11, 'Ramón Corona'), (12, '5 de Mayo'),
    (13, '16 de Septiembre'), (14, 'Allende'), (15, 'Independencia'), (16, 'Javier Mina');

UPDATE personas p
SET calle = c.calle || ' ' || (10 + abs(hashtext(p.id || 'numero')) % 390),
    colonia = d.colonia,
    codigo_postal = d.cp,
    municipio = 'Chapala',
    estado = 'Jalisco'
FROM demo_domicilios d, demo_calles c
WHERE d.n = 1 + abs(hashtext(p.id || 'colonia')) % 12
  AND c.n = 1 + abs(hashtext(p.id || 'calle')) % 16
  AND (p.codigo_postal IS NULL OR p.codigo_postal !~ '^\d{5}$'
       OR coalesce(btrim(p.calle), '') = '' OR coalesce(btrim(p.colonia), '') = ''
       OR coalesce(btrim(p.municipio), '') = '' OR coalesce(btrim(p.estado), '') = '');

UPDATE personas p
SET numero_telefono = '33' || lpad((abs(hashtext(p.id || 'telefono')) % 100000000)::text, 8, '0')
WHERE p.numero_telefono IS NULL OR p.numero_telefono !~ '^\d{10}$';

UPDATE personas p
SET apellido_materno = (ARRAY['Hernández', 'López', 'Ramírez', 'Torres', 'Flores', 'Gómez',
                              'Díaz', 'Morales', 'Ruiz', 'Navarro', 'Castañeda', 'Ochoa'])
                       [1 + abs(hashtext(p.id || 'materno')) % 12]
WHERE coalesce(btrim(p.apellido_materno), '') = '';

-- Tutor: madre o padre con el apellido del alumno.
UPDATE alumnos a
SET tutor = (ARRAY['Martha', 'Rosa María', 'José Luis', 'Guadalupe', 'Juan Carlos', 'Patricia',
                   'Miguel Ángel', 'Verónica', 'Francisco', 'Leticia', 'Jorge', 'Claudia'])
            [1 + abs(hashtext(a.id || 'tutor')) % 12] || ' ' || p.apellido_paterno
FROM personas p
WHERE p.id = a.id AND coalesce(btrim(a.tutor), '') = '';

UPDATE alumnos a
SET numero_tutor = '33' || lpad((abs(hashtext(a.id || 'tel-tutor')) % 100000000)::text, 8, '0')
WHERE a.numero_tutor IS NULL OR a.numero_tutor !~ '^\d{10}$';

UPDATE alumnos a
SET fecha_ingreso = TIMESTAMPTZ '2026-08-10 08:00:00-06'
WHERE a.fecha_ingreso IS NULL;

-- Docentes y coordinadores sin fila en docentes (las cuentas sembradas): la app
-- los crea siempre como Docente, así que se agrega para que tengan carrera y título.
INSERT INTO docentes (id)
SELECT p.id FROM personas p
WHERE p.rol IN ('DOCENTE', 'COORDINADOR')
ON CONFLICT (id) DO NOTHING;

UPDATE docentes d
SET carrera = 'Ing. en Sistemas Computacionales',
    titulo_edu = 'Maestría en Ciencias Computacionales'
WHERE d.id IN (SELECT id FROM demo_docente)
  AND coalesce(btrim(d.carrera), '') = '';

UPDATE docentes d
SET carrera = (ARRAY['Ing. en Sistemas Computacionales', 'Licenciatura en Matemáticas',
                     'Ingeniería Química', 'Licenciatura en Contaduría', 'Ingeniería Industrial',
                     'Licenciatura en Física'])[1 + abs(hashtext(d.id || 'carrera')) % 6]
WHERE coalesce(btrim(d.carrera), '') = '';

UPDATE docentes d
SET titulo_edu = (ARRAY['Maestría en Educación', 'Maestría en Ciencias Computacionales',
                        'Licenciatura', 'Maestría en Docencia', 'Doctorado en Educación'])
                 [1 + abs(hashtext(d.id || 'titulo')) % 5]
WHERE coalesce(btrim(d.titulo_edu), '') = '';
