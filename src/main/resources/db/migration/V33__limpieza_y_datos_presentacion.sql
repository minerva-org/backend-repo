-- Limpieza de datos de prueba y datos de demostración para la presentación.
--
-- Conserva:
--   * Las cuentas por defecto (docente, coordinador, director general, director de
--     plantel y ana.martinez) y las cuentas DEV.
--   * Los periodos y la configuración del periodo actual.
--   * Los alumnos con nombres realistas.
--   * El caché de extracción de documentos (extraccion_documento).
--
-- Borra todos los grupos, materias, quizzes, intentos, documentos y fuentes, y las
-- personas que no cumplen lo anterior. Los archivos en S3 quedan huérfanos, pero ya
-- no se referencian.
--
-- Crea:
--   * 6 materias de tronco común del segundo semestre de ISC (temarios TecNM).
--   * 9 alumnos nuevos.
--   * 6 grupos de ana.martinez en el periodo actual, con su currículo copiado.
--   * 3 quizzes por grupo (unidades 1, 2 y 3) con intentos y respuestas.
--
-- Todo es determinista (ids con md5) para que la migración dé el mismo resultado
-- en cualquier base.

-- 1. Personas que se conservan -------------------------------------------------
CREATE TEMP TABLE demo_personal ON COMMIT DROP AS
SELECT DISTINCT p.id
FROM personas p
LEFT JOIN usuarios u ON u.id_persona = p.id
WHERE lower(p.email) IN (
        'docente@chapala.edu.mx',
        'coordinador@chapala.edu.mx',
        'director.general@chapala.edu.mx',
        'director.plantel@chapala.edu.mx',
        'ana.martinez@chapala.edu.mx')
   OR (p.rol <> 'ALUMNO' AND lower(u.username) IN (
        'docente', 'coordinador', 'director_general', 'director_plantel', 'ana.martinez'))
   OR p.rol = 'DEV';

-- Nombre realista: solo letras (con acentos), al menos una vocal, sin tres letras
-- iguales seguidas, sin cinco consonantes seguidas y sin palabras de prueba.
CREATE TEMP TABLE demo_alumnos_conservados ON COMMIT DROP AS
SELECT p.id
FROM personas p
WHERE p.rol = 'ALUMNO'
  AND p.id NOT IN (SELECT id FROM demo_personal)
  AND EXISTS (SELECT 1 FROM alumnos a WHERE a.id = p.id)
  AND p.nombre ~ '^[A-Za-zÁÉÍÓÚÜÑáéíóúüñ]{3,}( [A-Za-zÁÉÍÓÚÜÑáéíóúüñ]{2,})*$'
  AND p.apellido_paterno ~ '^[A-Za-zÁÉÍÓÚÜÑáéíóúüñ]{3,}( [A-Za-zÁÉÍÓÚÜÑáéíóúüñ]{2,})*$'
  AND (p.apellido_materno IS NULL OR btrim(p.apellido_materno) = ''
       OR p.apellido_materno ~ '^[A-Za-zÁÉÍÓÚÜÑáéíóúüñ]{2,}( [A-Za-zÁÉÍÓÚÜÑáéíóúüñ]{2,})*$')
  AND p.nombre ~* '[aeiouáéíóúü]'
  AND p.apellido_paterno ~* '[aeiouáéíóúü]'
  AND lower(concat_ws(' ', p.nombre, p.apellido_paterno, p.apellido_materno)) !~ '([a-zñáéíóúü])\1\1'
  AND lower(concat_ws(' ', p.nombre, p.apellido_paterno, p.apellido_materno)) !~ '[bcdfghjklmnñpqrstvwxyz]{5}'
  AND lower(concat_ws(' ', p.nombre, p.apellido_paterno, p.apellido_materno))
      !~ '(^| )(alumn[oa]s?|estudiante|test\w*|prueba\w*|demo|default|usuario|ejemplo|nombre|apellido|asdf\w*|qwe\w*|foo|bar|baz|dummy|fake|bootstrap|sin)( |$)'
  AND lower(p.email) !~ '(test|prueba|demo|ejemplo|example|asdf|qwer|dummy|fake)';

-- 2. Borrado -------------------------------------------------------------------
DELETE FROM detalles_intentos;
DELETE FROM intentos;
DELETE FROM quiz_x_pregunta;
DELETE FROM quiz;
DELETE FROM opciones;
DELETE FROM pregunta;
DELETE FROM solicitudes_grupos;
DELETE FROM grupos_alumnos;
DELETE FROM conocimiento_curriculo_grupo;
DELETE FROM conocimiento_grupo;
DELETE FROM fuentes_grupo;
DELETE FROM contenido_grupo;
DELETE FROM concepto_grupo;
DELETE FROM tema_grupo;
DELETE FROM unidad_grupo;
DELETE FROM grupo;
DELETE FROM conocimiento_materia;
DELETE FROM concepto;
DELETE FROM tema;
DELETE FROM unidad;
UPDATE materia SET id_materia_base = NULL, id_documento_materia = NULL;
DELETE FROM materia;
DELETE FROM documentos;

DELETE FROM usuarios
WHERE id_persona NOT IN (SELECT id FROM demo_personal UNION SELECT id FROM demo_alumnos_conservados);
DELETE FROM alumnos
WHERE id NOT IN (SELECT id FROM demo_personal UNION SELECT id FROM demo_alumnos_conservados);
DELETE FROM docentes
WHERE id NOT IN (SELECT id FROM demo_personal UNION SELECT id FROM demo_alumnos_conservados);
DELETE FROM personas
WHERE id NOT IN (SELECT id FROM demo_personal UNION SELECT id FROM demo_alumnos_conservados);

-- 3. Docente, plantel y periodo ------------------------------------------------
CREATE TEMP TABLE demo_docente ON COMMIT DROP AS
SELECT p.id, p.id_plantel
FROM personas p
LEFT JOIN usuarios u ON u.id_persona = p.id
WHERE lower(p.email) = 'ana.martinez@chapala.edu.mx'
   OR (p.rol <> 'ALUMNO' AND lower(u.username) = 'ana.martinez')
ORDER BY (lower(p.email) = 'ana.martinez@chapala.edu.mx') DESC
LIMIT 1;

INSERT INTO docentes (id)
SELECT id FROM demo_docente
ON CONFLICT (id) DO NOTHING;

CREATE TEMP TABLE demo_periodo ON COMMIT DROP AS
SELECT COALESCE(
    (SELECT pe.id FROM configuraciones c JOIN periodos pe ON pe.id = c.valor WHERE c.id = 'PERIODO'),
    (SELECT pe.id FROM periodos pe ORDER BY pe.fecha_creacion DESC LIMIT 1)) AS id;

CREATE TEMP TABLE demo_plantel ON COMMIT DROP AS
SELECT pl.id,
       COALESCE(upper(substr((regexp_split_to_array(
           translate(btrim(pl.detalles), 'ÁÉÍÓÚÜÑáéíóúüñ', 'AEIOUUNaeiouun'), '\s+'))[2], 1, 3)), '') AS prefijo
FROM planteles pl
WHERE pl.id = COALESCE((SELECT id_plantel FROM demo_docente), (SELECT min(id) FROM planteles));

-- 4. Materias de tronco común con su árbol curricular -------------------------
INSERT INTO materia (id, detalles, prefijo, id_plan_estudio, id_plantel, activo) VALUES
    (md5('demo-materia-CINT')::uuid::text, 'Cálculo Integral', 'CINT2', NULL, NULL, TRUE),
    (md5('demo-materia-POO')::uuid::text, 'Programación Orientada a Objetos', 'POO2', NULL, NULL, TRUE),
    (md5('demo-materia-CONT')::uuid::text, 'Contabilidad Financiera', 'CONT2', NULL, NULL, TRUE),
    (md5('demo-materia-QUIM')::uuid::text, 'Química', 'QUIM2', NULL, NULL, TRUE),
    (md5('demo-materia-ALGL')::uuid::text, 'Álgebra Lineal', 'ALGL2', NULL, NULL, TRUE),
    (md5('demo-materia-PEST')::uuid::text, 'Probabilidad y Estadística', 'PEST2', NULL, NULL, TRUE);

INSERT INTO unidad (id, detalles, id_materia, activo, orden) VALUES
    (md5('demo-unidad-CINT-1')::uuid::text, 'Teorema fundamental del cálculo', md5('demo-materia-CINT')::uuid::text, TRUE, 1),
    (md5('demo-unidad-CINT-2')::uuid::text, 'Métodos de integración e integral indefinida', md5('demo-materia-CINT')::uuid::text, TRUE, 2),
    (md5('demo-unidad-CINT-3')::uuid::text, 'Aplicaciones de la integral', md5('demo-materia-CINT')::uuid::text, TRUE, 3),
    (md5('demo-unidad-CINT-4')::uuid::text, 'Series', md5('demo-materia-CINT')::uuid::text, TRUE, 4),
    (md5('demo-unidad-POO-1')::uuid::text, 'Introducción al paradigma de la programación orientada a objetos', md5('demo-materia-POO')::uuid::text, TRUE, 1),
    (md5('demo-unidad-POO-2')::uuid::text, 'Clases y objetos', md5('demo-materia-POO')::uuid::text, TRUE, 2),
    (md5('demo-unidad-POO-3')::uuid::text, 'Herencia', md5('demo-materia-POO')::uuid::text, TRUE, 3),
    (md5('demo-unidad-POO-4')::uuid::text, 'Polimorfismo', md5('demo-materia-POO')::uuid::text, TRUE, 4),
    (md5('demo-unidad-POO-5')::uuid::text, 'Excepciones', md5('demo-materia-POO')::uuid::text, TRUE, 5),
    (md5('demo-unidad-POO-6')::uuid::text, 'Flujos y archivos', md5('demo-materia-POO')::uuid::text, TRUE, 6),
    (md5('demo-unidad-CONT-1')::uuid::text, 'Conceptos generales de la contabilidad', md5('demo-materia-CONT')::uuid::text, TRUE, 1),
    (md5('demo-unidad-CONT-2')::uuid::text, 'Estados financieros', md5('demo-materia-CONT')::uuid::text, TRUE, 2),
    (md5('demo-unidad-CONT-3')::uuid::text, 'Teoría de la partida doble', md5('demo-materia-CONT')::uuid::text, TRUE, 3),
    (md5('demo-unidad-CONT-4')::uuid::text, 'Sistemas de registro', md5('demo-materia-CONT')::uuid::text, TRUE, 4),
    (md5('demo-unidad-CONT-5')::uuid::text, 'Análisis e interpretación de la información financiera', md5('demo-materia-CONT')::uuid::text, TRUE, 5),
    (md5('demo-unidad-QUIM-1')::uuid::text, 'Teoría cuántica y estructura atómica', md5('demo-materia-QUIM')::uuid::text, TRUE, 1),
    (md5('demo-unidad-QUIM-2')::uuid::text, 'Elementos químicos y su clasificación', md5('demo-materia-QUIM')::uuid::text, TRUE, 2),
    (md5('demo-unidad-QUIM-3')::uuid::text, 'Enlaces químicos', md5('demo-materia-QUIM')::uuid::text, TRUE, 3),
    (md5('demo-unidad-QUIM-4')::uuid::text, 'Reacciones químicas', md5('demo-materia-QUIM')::uuid::text, TRUE, 4),
    (md5('demo-unidad-ALGL-1')::uuid::text, 'Números complejos', md5('demo-materia-ALGL')::uuid::text, TRUE, 1),
    (md5('demo-unidad-ALGL-2')::uuid::text, 'Matrices y determinantes', md5('demo-materia-ALGL')::uuid::text, TRUE, 2),
    (md5('demo-unidad-ALGL-3')::uuid::text, 'Sistemas de ecuaciones lineales', md5('demo-materia-ALGL')::uuid::text, TRUE, 3),
    (md5('demo-unidad-ALGL-4')::uuid::text, 'Espacios vectoriales', md5('demo-materia-ALGL')::uuid::text, TRUE, 4),
    (md5('demo-unidad-ALGL-5')::uuid::text, 'Transformaciones lineales', md5('demo-materia-ALGL')::uuid::text, TRUE, 5),
    (md5('demo-unidad-PEST-1')::uuid::text, 'Estadística descriptiva', md5('demo-materia-PEST')::uuid::text, TRUE, 1),
    (md5('demo-unidad-PEST-2')::uuid::text, 'Fundamentos de la teoría de probabilidad', md5('demo-materia-PEST')::uuid::text, TRUE, 2),
    (md5('demo-unidad-PEST-3')::uuid::text, 'Variables aleatorias', md5('demo-materia-PEST')::uuid::text, TRUE, 3),
    (md5('demo-unidad-PEST-4')::uuid::text, 'Distribuciones de probabilidad', md5('demo-materia-PEST')::uuid::text, TRUE, 4),
    (md5('demo-unidad-PEST-5')::uuid::text, 'Regresión lineal', md5('demo-materia-PEST')::uuid::text, TRUE, 5),
    (md5('demo-unidad-PEST-6')::uuid::text, 'Estadística aplicada', md5('demo-materia-PEST')::uuid::text, TRUE, 6);

INSERT INTO tema (id, detalles, id_unidad, activo, orden) VALUES
    (md5('demo-tema-CINT-1-1')::uuid::text, 'Notación sumatoria y sumas de Riemann', md5('demo-unidad-CINT-1')::uuid::text, TRUE, 1),
    (md5('demo-tema-CINT-1-2')::uuid::text, 'Integral definida', md5('demo-unidad-CINT-1')::uuid::text, TRUE, 2),
    (md5('demo-tema-CINT-1-3')::uuid::text, 'Teorema fundamental del cálculo', md5('demo-unidad-CINT-1')::uuid::text, TRUE, 3),
    (md5('demo-tema-CINT-2-1')::uuid::text, 'Integral indefinida', md5('demo-unidad-CINT-2')::uuid::text, TRUE, 1),
    (md5('demo-tema-CINT-2-2')::uuid::text, 'Técnicas de integración', md5('demo-unidad-CINT-2')::uuid::text, TRUE, 2),
    (md5('demo-tema-CINT-2-3')::uuid::text, 'Integrales trigonométricas', md5('demo-unidad-CINT-2')::uuid::text, TRUE, 3),
    (md5('demo-tema-CINT-3-1')::uuid::text, 'Áreas', md5('demo-unidad-CINT-3')::uuid::text, TRUE, 1),
    (md5('demo-tema-CINT-3-2')::uuid::text, 'Longitud de curvas y volúmenes', md5('demo-unidad-CINT-3')::uuid::text, TRUE, 2),
    (md5('demo-tema-CINT-3-3')::uuid::text, 'Integrales impropias', md5('demo-unidad-CINT-3')::uuid::text, TRUE, 3),
    (md5('demo-tema-CINT-4-1')::uuid::text, 'Sucesiones y series', md5('demo-unidad-CINT-4')::uuid::text, TRUE, 1),
    (md5('demo-tema-CINT-4-2')::uuid::text, 'Convergencia de series', md5('demo-unidad-CINT-4')::uuid::text, TRUE, 2),
    (md5('demo-tema-CINT-4-3')::uuid::text, 'Serie de Taylor', md5('demo-unidad-CINT-4')::uuid::text, TRUE, 3),
    (md5('demo-tema-POO-1-1')::uuid::text, 'Elementos del modelo de objetos', md5('demo-unidad-POO-1')::uuid::text, TRUE, 1),
    (md5('demo-tema-POO-1-2')::uuid::text, 'Lenguaje de modelado unificado', md5('demo-unidad-POO-1')::uuid::text, TRUE, 2),
    (md5('demo-tema-POO-2-1')::uuid::text, 'Declaración de clases', md5('demo-unidad-POO-2')::uuid::text, TRUE, 1),
    (md5('demo-tema-POO-2-2')::uuid::text, 'Instanciación y referencias', md5('demo-unidad-POO-2')::uuid::text, TRUE, 2),
    (md5('demo-tema-POO-2-3')::uuid::text, 'Constructores y sobrecarga', md5('demo-unidad-POO-2')::uuid::text, TRUE, 3),
    (md5('demo-tema-POO-3-1')::uuid::text, 'Definición y clasificación', md5('demo-unidad-POO-3')::uuid::text, TRUE, 1),
    (md5('demo-tema-POO-3-2')::uuid::text, 'Reutilización de miembros heredados', md5('demo-unidad-POO-3')::uuid::text, TRUE, 2),
    (md5('demo-tema-POO-3-3')::uuid::text, 'Redefinición de métodos', md5('demo-unidad-POO-3')::uuid::text, TRUE, 3),
    (md5('demo-tema-POO-4-1')::uuid::text, 'Clases abstractas', md5('demo-unidad-POO-4')::uuid::text, TRUE, 1),
    (md5('demo-tema-POO-4-2')::uuid::text, 'Interfaces', md5('demo-unidad-POO-4')::uuid::text, TRUE, 2),
    (md5('demo-tema-POO-4-3')::uuid::text, 'Variables polimórficas', md5('demo-unidad-POO-4')::uuid::text, TRUE, 3),
    (md5('demo-tema-POO-5-1')::uuid::text, 'Tipos de excepciones', md5('demo-unidad-POO-5')::uuid::text, TRUE, 1),
    (md5('demo-tema-POO-5-2')::uuid::text, 'Gestión de excepciones', md5('demo-unidad-POO-5')::uuid::text, TRUE, 2),
    (md5('demo-tema-POO-6-1')::uuid::text, 'Clasificación de archivos', md5('demo-unidad-POO-6')::uuid::text, TRUE, 1),
    (md5('demo-tema-POO-6-2')::uuid::text, 'Manejo de objetos persistentes', md5('demo-unidad-POO-6')::uuid::text, TRUE, 2),
    (md5('demo-tema-CONT-1-1')::uuid::text, 'Concepto de contabilidad', md5('demo-unidad-CONT-1')::uuid::text, TRUE, 1),
    (md5('demo-tema-CONT-1-2')::uuid::text, 'Información financiera', md5('demo-unidad-CONT-1')::uuid::text, TRUE, 2),
    (md5('demo-tema-CONT-1-3')::uuid::text, 'Formas de organización de las entidades', md5('demo-unidad-CONT-1')::uuid::text, TRUE, 3),
    (md5('demo-tema-CONT-2-1')::uuid::text, 'Estado de situación financiera', md5('demo-unidad-CONT-2')::uuid::text, TRUE, 1),
    (md5('demo-tema-CONT-2-2')::uuid::text, 'Estado de resultados', md5('demo-unidad-CONT-2')::uuid::text, TRUE, 2),
    (md5('demo-tema-CONT-3-1')::uuid::text, 'La cuenta', md5('demo-unidad-CONT-3')::uuid::text, TRUE, 1),
    (md5('demo-tema-CONT-3-2')::uuid::text, 'Reglas del cargo y del abono', md5('demo-unidad-CONT-3')::uuid::text, TRUE, 2),
    (md5('demo-tema-CONT-4-1')::uuid::text, 'Sistemas de registro', md5('demo-unidad-CONT-4')::uuid::text, TRUE, 1),
    (md5('demo-tema-CONT-4-2')::uuid::text, 'Métodos de valuación de inventarios', md5('demo-unidad-CONT-4')::uuid::text, TRUE, 2),
    (md5('demo-tema-CONT-5-1')::uuid::text, 'Métodos de análisis', md5('demo-unidad-CONT-5')::uuid::text, TRUE, 1),
    (md5('demo-tema-QUIM-1-1')::uuid::text, 'El átomo y sus partículas subatómicas', md5('demo-unidad-QUIM-1')::uuid::text, TRUE, 1),
    (md5('demo-tema-QUIM-1-2')::uuid::text, 'Teoría atómica de Bohr', md5('demo-unidad-QUIM-1')::uuid::text, TRUE, 2),
    (md5('demo-tema-QUIM-1-3')::uuid::text, 'Teoría cuántica', md5('demo-unidad-QUIM-1')::uuid::text, TRUE, 3),
    (md5('demo-tema-QUIM-1-4')::uuid::text, 'Distribución electrónica', md5('demo-unidad-QUIM-1')::uuid::text, TRUE, 4),
    (md5('demo-tema-QUIM-2-1')::uuid::text, 'Clasificación periódica moderna', md5('demo-unidad-QUIM-2')::uuid::text, TRUE, 1),
    (md5('demo-tema-QUIM-2-2')::uuid::text, 'Propiedades atómicas y su variación periódica', md5('demo-unidad-QUIM-2')::uuid::text, TRUE, 2),
    (md5('demo-tema-QUIM-2-3')::uuid::text, 'Impacto económico y ambiental de los elementos', md5('demo-unidad-QUIM-2')::uuid::text, TRUE, 3),
    (md5('demo-tema-QUIM-3-1')::uuid::text, 'Concepto de enlace químico', md5('demo-unidad-QUIM-3')::uuid::text, TRUE, 1),
    (md5('demo-tema-QUIM-3-2')::uuid::text, 'Enlace covalente', md5('demo-unidad-QUIM-3')::uuid::text, TRUE, 2),
    (md5('demo-tema-QUIM-3-3')::uuid::text, 'Enlace iónico', md5('demo-unidad-QUIM-3')::uuid::text, TRUE, 3),
    (md5('demo-tema-QUIM-4-1')::uuid::text, 'Tipos de reacciones', md5('demo-unidad-QUIM-4')::uuid::text, TRUE, 1),
    (md5('demo-tema-QUIM-4-2')::uuid::text, 'Estequiometría', md5('demo-unidad-QUIM-4')::uuid::text, TRUE, 2),
    (md5('demo-tema-ALGL-1-1')::uuid::text, 'Definición y operaciones fundamentales', md5('demo-unidad-ALGL-1')::uuid::text, TRUE, 1),
    (md5('demo-tema-ALGL-1-2')::uuid::text, 'Forma polar y exponencial', md5('demo-unidad-ALGL-1')::uuid::text, TRUE, 2),
    (md5('demo-tema-ALGL-2-1')::uuid::text, 'Matrices', md5('demo-unidad-ALGL-2')::uuid::text, TRUE, 1),
    (md5('demo-tema-ALGL-2-2')::uuid::text, 'Determinantes', md5('demo-unidad-ALGL-2')::uuid::text, TRUE, 2),
    (md5('demo-tema-ALGL-3-1')::uuid::text, 'Clasificación de los sistemas', md5('demo-unidad-ALGL-3')::uuid::text, TRUE, 1),
    (md5('demo-tema-ALGL-3-2')::uuid::text, 'Métodos de solución', md5('demo-unidad-ALGL-3')::uuid::text, TRUE, 2),
    (md5('demo-tema-ALGL-4-1')::uuid::text, 'Espacios y subespacios vectoriales', md5('demo-unidad-ALGL-4')::uuid::text, TRUE, 1),
    (md5('demo-tema-ALGL-4-2')::uuid::text, 'Producto interno', md5('demo-unidad-ALGL-4')::uuid::text, TRUE, 2),
    (md5('demo-tema-ALGL-5-1')::uuid::text, 'Definición de transformación lineal', md5('demo-unidad-ALGL-5')::uuid::text, TRUE, 1),
    (md5('demo-tema-ALGL-5-2')::uuid::text, 'Representación matricial', md5('demo-unidad-ALGL-5')::uuid::text, TRUE, 2),
    (md5('demo-tema-PEST-1-1')::uuid::text, 'Conceptos básicos de estadística', md5('demo-unidad-PEST-1')::uuid::text, TRUE, 1),
    (md5('demo-tema-PEST-1-2')::uuid::text, 'Medidas de tendencia central', md5('demo-unidad-PEST-1')::uuid::text, TRUE, 2),
    (md5('demo-tema-PEST-1-3')::uuid::text, 'Medidas de dispersión', md5('demo-unidad-PEST-1')::uuid::text, TRUE, 3),
    (md5('demo-tema-PEST-1-4')::uuid::text, 'Distribución de frecuencias', md5('demo-unidad-PEST-1')::uuid::text, TRUE, 4),
    (md5('demo-tema-PEST-2-1')::uuid::text, 'Técnicas de conteo', md5('demo-unidad-PEST-2')::uuid::text, TRUE, 1),
    (md5('demo-tema-PEST-2-2')::uuid::text, 'Probabilidad de eventos', md5('demo-unidad-PEST-2')::uuid::text, TRUE, 2),
    (md5('demo-tema-PEST-2-3')::uuid::text, 'Probabilidad condicional', md5('demo-unidad-PEST-2')::uuid::text, TRUE, 3),
    (md5('demo-tema-PEST-3-1')::uuid::text, 'Variables aleatorias discretas', md5('demo-unidad-PEST-3')::uuid::text, TRUE, 1),
    (md5('demo-tema-PEST-3-2')::uuid::text, 'Variables aleatorias continuas', md5('demo-unidad-PEST-3')::uuid::text, TRUE, 2),
    (md5('demo-tema-PEST-4-1')::uuid::text, 'Distribuciones discretas', md5('demo-unidad-PEST-4')::uuid::text, TRUE, 1),
    (md5('demo-tema-PEST-4-2')::uuid::text, 'Distribuciones continuas', md5('demo-unidad-PEST-4')::uuid::text, TRUE, 2),
    (md5('demo-tema-PEST-5-1')::uuid::text, 'Regresión y correlación', md5('demo-unidad-PEST-5')::uuid::text, TRUE, 1),
    (md5('demo-tema-PEST-6-1')::uuid::text, 'Muestreo', md5('demo-unidad-PEST-6')::uuid::text, TRUE, 1),
    (md5('demo-tema-PEST-6-2')::uuid::text, 'Estimación', md5('demo-unidad-PEST-6')::uuid::text, TRUE, 2);

INSERT INTO concepto (id, detalles, id_tema, activo) VALUES
    (md5('demo-concepto-CINT-Notación sumatoria')::uuid::text, 'Notación sumatoria', md5('demo-tema-CINT-1-1')::uuid::text, TRUE),
    (md5('demo-concepto-CINT-Sumas de Riemann')::uuid::text, 'Sumas de Riemann', md5('demo-tema-CINT-1-1')::uuid::text, TRUE),
    (md5('demo-concepto-CINT-Definición de integral definida')::uuid::text, 'Definición de integral definida', md5('demo-tema-CINT-1-2')::uuid::text, TRUE),
    (md5('demo-concepto-CINT-Propiedades de la integral definida')::uuid::text, 'Propiedades de la integral definida', md5('demo-tema-CINT-1-2')::uuid::text, TRUE),
    (md5('demo-concepto-CINT-Función primitiva')::uuid::text, 'Función primitiva', md5('demo-tema-CINT-1-3')::uuid::text, TRUE),
    (md5('demo-concepto-CINT-Teorema fundamental del cálculo')::uuid::text, 'Teorema fundamental del cálculo', md5('demo-tema-CINT-1-3')::uuid::text, TRUE),
    (md5('demo-concepto-CINT-Definición de integral indefinida')::uuid::text, 'Definición de integral indefinida', md5('demo-tema-CINT-2-1')::uuid::text, TRUE),
    (md5('demo-concepto-CINT-Integrales directas')::uuid::text, 'Integrales directas', md5('demo-tema-CINT-2-1')::uuid::text, TRUE),
    (md5('demo-concepto-CINT-Cambio de variable')::uuid::text, 'Cambio de variable', md5('demo-tema-CINT-2-2')::uuid::text, TRUE),
    (md5('demo-concepto-CINT-Integración por partes')::uuid::text, 'Integración por partes', md5('demo-tema-CINT-2-2')::uuid::text, TRUE),
    (md5('demo-concepto-CINT-Fracciones parciales')::uuid::text, 'Fracciones parciales', md5('demo-tema-CINT-2-2')::uuid::text, TRUE),
    (md5('demo-concepto-CINT-Integrales trigonométricas')::uuid::text, 'Integrales trigonométricas', md5('demo-tema-CINT-2-3')::uuid::text, TRUE),
    (md5('demo-concepto-CINT-Sustitución trigonométrica')::uuid::text, 'Sustitución trigonométrica', md5('demo-tema-CINT-2-3')::uuid::text, TRUE),
    (md5('demo-concepto-CINT-Área bajo la curva')::uuid::text, 'Área bajo la curva', md5('demo-tema-CINT-3-1')::uuid::text, TRUE),
    (md5('demo-concepto-CINT-Área entre curvas')::uuid::text, 'Área entre curvas', md5('demo-tema-CINT-3-1')::uuid::text, TRUE),
    (md5('demo-concepto-CINT-Longitud de curvas')::uuid::text, 'Longitud de curvas', md5('demo-tema-CINT-3-2')::uuid::text, TRUE),
    (md5('demo-concepto-CINT-Volúmenes de sólidos de revolución')::uuid::text, 'Volúmenes de sólidos de revolución', md5('demo-tema-CINT-3-2')::uuid::text, TRUE),
    (md5('demo-concepto-CINT-Integrales impropias')::uuid::text, 'Integrales impropias', md5('demo-tema-CINT-3-3')::uuid::text, TRUE),
    (md5('demo-concepto-CINT-Definición de sucesión')::uuid::text, 'Definición de sucesión', md5('demo-tema-CINT-4-1')::uuid::text, TRUE),
    (md5('demo-concepto-CINT-Definición de serie')::uuid::text, 'Definición de serie', md5('demo-tema-CINT-4-1')::uuid::text, TRUE),
    (md5('demo-concepto-CINT-Criterio de la razón')::uuid::text, 'Criterio de la razón', md5('demo-tema-CINT-4-2')::uuid::text, TRUE),
    (md5('demo-concepto-CINT-Radio de convergencia')::uuid::text, 'Radio de convergencia', md5('demo-tema-CINT-4-2')::uuid::text, TRUE),
    (md5('demo-concepto-CINT-Serie de Taylor')::uuid::text, 'Serie de Taylor', md5('demo-tema-CINT-4-3')::uuid::text, TRUE),
    (md5('demo-concepto-POO-Clases y objetos')::uuid::text, 'Clases y objetos', md5('demo-tema-POO-1-1')::uuid::text, TRUE),
    (md5('demo-concepto-POO-Abstracción')::uuid::text, 'Abstracción', md5('demo-tema-POO-1-1')::uuid::text, TRUE),
    (md5('demo-concepto-POO-Encapsulamiento')::uuid::text, 'Encapsulamiento', md5('demo-tema-POO-1-1')::uuid::text, TRUE),
    (md5('demo-concepto-POO-Diagrama de clases')::uuid::text, 'Diagrama de clases', md5('demo-tema-POO-1-2')::uuid::text, TRUE),
    (md5('demo-concepto-POO-Atributos y métodos')::uuid::text, 'Atributos y métodos', md5('demo-tema-POO-2-1')::uuid::text, TRUE),
    (md5('demo-concepto-POO-Modificadores de acceso')::uuid::text, 'Modificadores de acceso', md5('demo-tema-POO-2-1')::uuid::text, TRUE),
    (md5('demo-concepto-POO-Instanciación de una clase')::uuid::text, 'Instanciación de una clase', md5('demo-tema-POO-2-2')::uuid::text, TRUE),
    (md5('demo-concepto-POO-Referencia this')::uuid::text, 'Referencia this', md5('demo-tema-POO-2-2')::uuid::text, TRUE),
    (md5('demo-concepto-POO-Constructores')::uuid::text, 'Constructores', md5('demo-tema-POO-2-3')::uuid::text, TRUE),
    (md5('demo-concepto-POO-Sobrecarga de métodos')::uuid::text, 'Sobrecarga de métodos', md5('demo-tema-POO-2-3')::uuid::text, TRUE),
    (md5('demo-concepto-POO-Clase base y clase derivada')::uuid::text, 'Clase base y clase derivada', md5('demo-tema-POO-3-1')::uuid::text, TRUE),
    (md5('demo-concepto-POO-Herencia simple y múltiple')::uuid::text, 'Herencia simple y múltiple', md5('demo-tema-POO-3-1')::uuid::text, TRUE),
    (md5('demo-concepto-POO-Referencia super')::uuid::text, 'Referencia super', md5('demo-tema-POO-3-2')::uuid::text, TRUE),
    (md5('demo-concepto-POO-Constructores en clases derivadas')::uuid::text, 'Constructores en clases derivadas', md5('demo-tema-POO-3-2')::uuid::text, TRUE),
    (md5('demo-concepto-POO-Sobrescritura de métodos')::uuid::text, 'Sobrescritura de métodos', md5('demo-tema-POO-3-3')::uuid::text, TRUE),
    (md5('demo-concepto-POO-Métodos abstractos')::uuid::text, 'Métodos abstractos', md5('demo-tema-POO-4-1')::uuid::text, TRUE),
    (md5('demo-concepto-POO-Implementación de interfaces')::uuid::text, 'Implementación de interfaces', md5('demo-tema-POO-4-2')::uuid::text, TRUE),
    (md5('demo-concepto-POO-Genéricos')::uuid::text, 'Genéricos', md5('demo-tema-POO-4-3')::uuid::text, TRUE),
    (md5('demo-concepto-POO-Excepciones verificadas y no verificadas')::uuid::text, 'Excepciones verificadas y no verificadas', md5('demo-tema-POO-5-1')::uuid::text, TRUE),
    (md5('demo-concepto-POO-Bloques try, catch y finally')::uuid::text, 'Bloques try, catch y finally', md5('demo-tema-POO-5-2')::uuid::text, TRUE),
    (md5('demo-concepto-POO-Excepciones definidas por el usuario')::uuid::text, 'Excepciones definidas por el usuario', md5('demo-tema-POO-5-2')::uuid::text, TRUE),
    (md5('demo-concepto-POO-Archivos de texto y binarios')::uuid::text, 'Archivos de texto y binarios', md5('demo-tema-POO-6-1')::uuid::text, TRUE),
    (md5('demo-concepto-POO-Serialización')::uuid::text, 'Serialización', md5('demo-tema-POO-6-2')::uuid::text, TRUE),
    (md5('demo-concepto-CONT-Definición de contabilidad')::uuid::text, 'Definición de contabilidad', md5('demo-tema-CONT-1-1')::uuid::text, TRUE),
    (md5('demo-concepto-CONT-Objetivo de la información financiera')::uuid::text, 'Objetivo de la información financiera', md5('demo-tema-CONT-1-2')::uuid::text, TRUE),
    (md5('demo-concepto-CONT-Usuarios de la información financiera')::uuid::text, 'Usuarios de la información financiera', md5('demo-tema-CONT-1-2')::uuid::text, TRUE),
    (md5('demo-concepto-CONT-Tipos de entidades')::uuid::text, 'Tipos de entidades', md5('demo-tema-CONT-1-3')::uuid::text, TRUE),
    (md5('demo-concepto-CONT-Activo, pasivo y capital')::uuid::text, 'Activo, pasivo y capital', md5('demo-tema-CONT-2-1')::uuid::text, TRUE),
    (md5('demo-concepto-CONT-Clasificación del activo')::uuid::text, 'Clasificación del activo', md5('demo-tema-CONT-2-1')::uuid::text, TRUE),
    (md5('demo-concepto-CONT-Ingresos y egresos')::uuid::text, 'Ingresos y egresos', md5('demo-tema-CONT-2-2')::uuid::text, TRUE),
    (md5('demo-concepto-CONT-Utilidad de operación')::uuid::text, 'Utilidad de operación', md5('demo-tema-CONT-2-2')::uuid::text, TRUE),
    (md5('demo-concepto-CONT-Elementos de la cuenta')::uuid::text, 'Elementos de la cuenta', md5('demo-tema-CONT-3-1')::uuid::text, TRUE),
    (md5('demo-concepto-CONT-Cargo y abono')::uuid::text, 'Cargo y abono', md5('demo-tema-CONT-3-2')::uuid::text, TRUE),
    (md5('demo-concepto-CONT-Partida doble')::uuid::text, 'Partida doble', md5('demo-tema-CONT-3-2')::uuid::text, TRUE),
    (md5('demo-concepto-CONT-Sistema analítico')::uuid::text, 'Sistema analítico', md5('demo-tema-CONT-4-1')::uuid::text, TRUE),
    (md5('demo-concepto-CONT-Inventarios perpetuos')::uuid::text, 'Inventarios perpetuos', md5('demo-tema-CONT-4-1')::uuid::text, TRUE),
    (md5('demo-concepto-CONT-Método PEPS')::uuid::text, 'Método PEPS', md5('demo-tema-CONT-4-2')::uuid::text, TRUE),
    (md5('demo-concepto-CONT-Costo promedio')::uuid::text, 'Costo promedio', md5('demo-tema-CONT-4-2')::uuid::text, TRUE),
    (md5('demo-concepto-CONT-Razones financieras')::uuid::text, 'Razones financieras', md5('demo-tema-CONT-5-1')::uuid::text, TRUE),
    (md5('demo-concepto-CONT-Porcientos integrales')::uuid::text, 'Porcientos integrales', md5('demo-tema-CONT-5-1')::uuid::text, TRUE),
    (md5('demo-concepto-CONT-Método de tendencias')::uuid::text, 'Método de tendencias', md5('demo-tema-CONT-5-1')::uuid::text, TRUE),
    (md5('demo-concepto-QUIM-Partículas subatómicas')::uuid::text, 'Partículas subatómicas', md5('demo-tema-QUIM-1-1')::uuid::text, TRUE),
    (md5('demo-concepto-QUIM-Radiactividad')::uuid::text, 'Radiactividad', md5('demo-tema-QUIM-1-1')::uuid::text, TRUE),
    (md5('demo-concepto-QUIM-Modelo atómico de Bohr')::uuid::text, 'Modelo atómico de Bohr', md5('demo-tema-QUIM-1-2')::uuid::text, TRUE),
    (md5('demo-concepto-QUIM-Números cuánticos')::uuid::text, 'Números cuánticos', md5('demo-tema-QUIM-1-3')::uuid::text, TRUE),
    (md5('demo-concepto-QUIM-Principio de incertidumbre de Heisenberg')::uuid::text, 'Principio de incertidumbre de Heisenberg', md5('demo-tema-QUIM-1-3')::uuid::text, TRUE),
    (md5('demo-concepto-QUIM-Principio de Aufbau')::uuid::text, 'Principio de Aufbau', md5('demo-tema-QUIM-1-4')::uuid::text, TRUE),
    (md5('demo-concepto-QUIM-Principio de exclusión de Pauli')::uuid::text, 'Principio de exclusión de Pauli', md5('demo-tema-QUIM-1-4')::uuid::text, TRUE),
    (md5('demo-concepto-QUIM-Regla de Hund')::uuid::text, 'Regla de Hund', md5('demo-tema-QUIM-1-4')::uuid::text, TRUE),
    (md5('demo-concepto-QUIM-Grupos y periodos')::uuid::text, 'Grupos y periodos', md5('demo-tema-QUIM-2-1')::uuid::text, TRUE),
    (md5('demo-concepto-QUIM-Radio atómico')::uuid::text, 'Radio atómico', md5('demo-tema-QUIM-2-2')::uuid::text, TRUE),
    (md5('demo-concepto-QUIM-Energía de ionización')::uuid::text, 'Energía de ionización', md5('demo-tema-QUIM-2-2')::uuid::text, TRUE),
    (md5('demo-concepto-QUIM-Electronegatividad')::uuid::text, 'Electronegatividad', md5('demo-tema-QUIM-2-2')::uuid::text, TRUE),
    (md5('demo-concepto-QUIM-Elementos contaminantes')::uuid::text, 'Elementos contaminantes', md5('demo-tema-QUIM-2-3')::uuid::text, TRUE),
    (md5('demo-concepto-QUIM-Regla del octeto')::uuid::text, 'Regla del octeto', md5('demo-tema-QUIM-3-1')::uuid::text, TRUE),
    (md5('demo-concepto-QUIM-Enlace covalente')::uuid::text, 'Enlace covalente', md5('demo-tema-QUIM-3-2')::uuid::text, TRUE),
    (md5('demo-concepto-QUIM-Enlace covalente polar y no polar')::uuid::text, 'Enlace covalente polar y no polar', md5('demo-tema-QUIM-3-2')::uuid::text, TRUE),
    (md5('demo-concepto-QUIM-Formación del enlace iónico')::uuid::text, 'Formación del enlace iónico', md5('demo-tema-QUIM-3-3')::uuid::text, TRUE),
    (md5('demo-concepto-QUIM-Combinación y descomposición')::uuid::text, 'Combinación y descomposición', md5('demo-tema-QUIM-4-1')::uuid::text, TRUE),
    (md5('demo-concepto-QUIM-Óxido-reducción')::uuid::text, 'Óxido-reducción', md5('demo-tema-QUIM-4-1')::uuid::text, TRUE),
    (md5('demo-concepto-QUIM-Cálculos estequiométricos')::uuid::text, 'Cálculos estequiométricos', md5('demo-tema-QUIM-4-2')::uuid::text, TRUE),
    (md5('demo-concepto-ALGL-Definición de número complejo')::uuid::text, 'Definición de número complejo', md5('demo-tema-ALGL-1-1')::uuid::text, TRUE),
    (md5('demo-concepto-ALGL-Operaciones con números complejos')::uuid::text, 'Operaciones con números complejos', md5('demo-tema-ALGL-1-1')::uuid::text, TRUE),
    (md5('demo-concepto-ALGL-Módulo y argumento')::uuid::text, 'Módulo y argumento', md5('demo-tema-ALGL-1-2')::uuid::text, TRUE),
    (md5('demo-concepto-ALGL-Teorema de De Moivre')::uuid::text, 'Teorema de De Moivre', md5('demo-tema-ALGL-1-2')::uuid::text, TRUE),
    (md5('demo-concepto-ALGL-Operaciones con matrices')::uuid::text, 'Operaciones con matrices', md5('demo-tema-ALGL-2-1')::uuid::text, TRUE),
    (md5('demo-concepto-ALGL-Matriz inversa')::uuid::text, 'Matriz inversa', md5('demo-tema-ALGL-2-1')::uuid::text, TRUE),
    (md5('demo-concepto-ALGL-Cálculo de determinantes')::uuid::text, 'Cálculo de determinantes', md5('demo-tema-ALGL-2-2')::uuid::text, TRUE),
    (md5('demo-concepto-ALGL-Propiedades de los determinantes')::uuid::text, 'Propiedades de los determinantes', md5('demo-tema-ALGL-2-2')::uuid::text, TRUE),
    (md5('demo-concepto-ALGL-Tipos de solución')::uuid::text, 'Tipos de solución', md5('demo-tema-ALGL-3-1')::uuid::text, TRUE),
    (md5('demo-concepto-ALGL-Método de Gauss-Jordan')::uuid::text, 'Método de Gauss-Jordan', md5('demo-tema-ALGL-3-2')::uuid::text, TRUE),
    (md5('demo-concepto-ALGL-Regla de Cramer')::uuid::text, 'Regla de Cramer', md5('demo-tema-ALGL-3-2')::uuid::text, TRUE),
    (md5('demo-concepto-ALGL-Independencia lineal')::uuid::text, 'Independencia lineal', md5('demo-tema-ALGL-4-1')::uuid::text, TRUE),
    (md5('demo-concepto-ALGL-Base y dimensión')::uuid::text, 'Base y dimensión', md5('demo-tema-ALGL-4-1')::uuid::text, TRUE),
    (md5('demo-concepto-ALGL-Proceso de Gram-Schmidt')::uuid::text, 'Proceso de Gram-Schmidt', md5('demo-tema-ALGL-4-2')::uuid::text, TRUE),
    (md5('demo-concepto-ALGL-Núcleo e imagen')::uuid::text, 'Núcleo e imagen', md5('demo-tema-ALGL-5-1')::uuid::text, TRUE),
    (md5('demo-concepto-ALGL-Matriz de una transformación lineal')::uuid::text, 'Matriz de una transformación lineal', md5('demo-tema-ALGL-5-2')::uuid::text, TRUE),
    (md5('demo-concepto-PEST-Población y muestra')::uuid::text, 'Población y muestra', md5('demo-tema-PEST-1-1')::uuid::text, TRUE),
    (md5('demo-concepto-PEST-Media aritmética')::uuid::text, 'Media aritmética', md5('demo-tema-PEST-1-2')::uuid::text, TRUE),
    (md5('demo-concepto-PEST-Mediana y moda')::uuid::text, 'Mediana y moda', md5('demo-tema-PEST-1-2')::uuid::text, TRUE),
    (md5('demo-concepto-PEST-Varianza y desviación estándar')::uuid::text, 'Varianza y desviación estándar', md5('demo-tema-PEST-1-3')::uuid::text, TRUE),
    (md5('demo-concepto-PEST-Histogramas')::uuid::text, 'Histogramas', md5('demo-tema-PEST-1-4')::uuid::text, TRUE),
    (md5('demo-concepto-PEST-Permutaciones')::uuid::text, 'Permutaciones', md5('demo-tema-PEST-2-1')::uuid::text, TRUE),
    (md5('demo-concepto-PEST-Combinaciones')::uuid::text, 'Combinaciones', md5('demo-tema-PEST-2-1')::uuid::text, TRUE),
    (md5('demo-concepto-PEST-Espacio muestral y eventos')::uuid::text, 'Espacio muestral y eventos', md5('demo-tema-PEST-2-2')::uuid::text, TRUE),
    (md5('demo-concepto-PEST-Probabilidad condicional')::uuid::text, 'Probabilidad condicional', md5('demo-tema-PEST-2-3')::uuid::text, TRUE),
    (md5('demo-concepto-PEST-Regla de Bayes')::uuid::text, 'Regla de Bayes', md5('demo-tema-PEST-2-3')::uuid::text, TRUE),
    (md5('demo-concepto-PEST-Valor esperado')::uuid::text, 'Valor esperado', md5('demo-tema-PEST-3-1')::uuid::text, TRUE),
    (md5('demo-concepto-PEST-Varianza de una variable discreta')::uuid::text, 'Varianza de una variable discreta', md5('demo-tema-PEST-3-1')::uuid::text, TRUE),
    (md5('demo-concepto-PEST-Función de densidad')::uuid::text, 'Función de densidad', md5('demo-tema-PEST-3-2')::uuid::text, TRUE),
    (md5('demo-concepto-PEST-Función de distribución acumulada')::uuid::text, 'Función de distribución acumulada', md5('demo-tema-PEST-3-2')::uuid::text, TRUE),
    (md5('demo-concepto-PEST-Distribución binomial')::uuid::text, 'Distribución binomial', md5('demo-tema-PEST-4-1')::uuid::text, TRUE),
    (md5('demo-concepto-PEST-Distribución de Poisson')::uuid::text, 'Distribución de Poisson', md5('demo-tema-PEST-4-1')::uuid::text, TRUE),
    (md5('demo-concepto-PEST-Distribución normal')::uuid::text, 'Distribución normal', md5('demo-tema-PEST-4-2')::uuid::text, TRUE),
    (md5('demo-concepto-PEST-Regresión lineal simple')::uuid::text, 'Regresión lineal simple', md5('demo-tema-PEST-5-1')::uuid::text, TRUE),
    (md5('demo-concepto-PEST-Coeficiente de correlación')::uuid::text, 'Coeficiente de correlación', md5('demo-tema-PEST-5-1')::uuid::text, TRUE),
    (md5('demo-concepto-PEST-Teorema del límite central')::uuid::text, 'Teorema del límite central', md5('demo-tema-PEST-6-1')::uuid::text, TRUE),
    (md5('demo-concepto-PEST-Estimación por intervalo')::uuid::text, 'Estimación por intervalo', md5('demo-tema-PEST-6-2')::uuid::text, TRUE);

-- 5. Alumnos nuevos -----------------------------------------------------------
-- Se reutiliza un alumno conservado si ya existe con el mismo correo o con el mismo
-- primer nombre y primer apellido.
CREATE TEMP TABLE demo_alumnos_nuevos (
    n INT, nombre TEXT, apellido TEXT, email TEXT, username TEXT, id TEXT
) ON COMMIT DROP;
INSERT INTO demo_alumnos_nuevos (n, nombre, apellido, email, username) VALUES
    (1, 'Manuel', 'Amezola', 'manuel.amezola@chapala.edu.mx', 'manuel.amezola'),
    (2, 'Isaac', 'Beltrán', 'isaac.beltran@chapala.edu.mx', 'isaac.beltran'),
    (3, 'Irvin', 'Carrillo', 'irvin.carrillo@chapala.edu.mx', 'irvin.carrillo'),
    (4, 'Francisco', 'Cazarez', 'francisco.cazarez@chapala.edu.mx', 'francisco.cazarez'),
    (5, 'Edgar', 'Cervantes', 'edgar.cervantes@chapala.edu.mx', 'edgar.cervantes'),
    (6, 'Jose', 'Cruz', 'jose.cruz@chapala.edu.mx', 'jose.cruz'),
    (7, 'Joel', 'Ibarra', 'joel.ibarra@chapala.edu.mx', 'joel.ibarra'),
    (8, 'Martin', 'Nevarez', 'martin.nevarez@chapala.edu.mx', 'martin.nevarez'),
    (9, 'Alejandra', 'Garcia', 'alejandra.garcia@chapala.edu.mx', 'alejandra.garcia');

UPDATE demo_alumnos_nuevos d
SET id = COALESCE(
    (SELECT p.id FROM personas p WHERE lower(p.email) = d.email AND p.rol = 'ALUMNO' LIMIT 1),
    (SELECT p.id FROM personas p
     WHERE p.rol = 'ALUMNO'
       AND lower(translate(split_part(btrim(p.nombre), ' ', 1), 'ÁÉÍÓÚÜÑáéíóúüñ', 'AEIOUUNaeiouun'))
           = lower(translate(d.nombre, 'ÁÉÍÓÚÜÑáéíóúüñ', 'AEIOUUNaeiouun'))
       AND lower(translate(split_part(btrim(p.apellido_paterno), ' ', 1), 'ÁÉÍÓÚÜÑáéíóúüñ', 'AEIOUUNaeiouun'))
           = lower(translate(d.apellido, 'ÁÉÍÓÚÜÑáéíóúüñ', 'AEIOUUNaeiouun'))
     ORDER BY p.id LIMIT 1),
    md5('demo-alumno-' || d.n)::uuid::text);

-- Si el alumno ya existía, se deja con su primer nombre y su primer apellido.
UPDATE personas p
SET nombre = d.nombre, apellido_paterno = d.apellido, apellido_materno = NULL
FROM demo_alumnos_nuevos d
WHERE p.id = d.id;

INSERT INTO personas (id, nombre, apellido_paterno, apellido_materno, email, rol, id_plantel, activo)
SELECT d.id, d.nombre, d.apellido, NULL, d.email, 'ALUMNO', (SELECT id FROM demo_plantel), TRUE
FROM demo_alumnos_nuevos d
WHERE NOT EXISTS (SELECT 1 FROM personas p WHERE p.id = d.id)
  AND NOT EXISTS (SELECT 1 FROM personas p WHERE lower(p.email) = d.email)
  AND EXISTS (SELECT 1 FROM demo_plantel);

INSERT INTO alumnos (id, tutor, numero_tutor, fecha_ingreso, promedio_general)
SELECT d.id, NULL, NULL, TIMESTAMPTZ '2026-08-10 08:00:00-06', 0
FROM demo_alumnos_nuevos d
WHERE EXISTS (SELECT 1 FROM personas p WHERE p.id = d.id)
ON CONFLICT (id) DO NOTHING;

-- Misma contraseña que las cuentas sembradas por defecto (V9).
INSERT INTO usuarios (username, password, reestablecimiento, id_persona)
SELECT d.username, '$2a$10$uQLQWy0yPw1QkIbK4U4c7e07jZeThR6OzjkRwwPbJuxWZQq5RivXa', FALSE, d.id
FROM demo_alumnos_nuevos d
WHERE EXISTS (SELECT 1 FROM personas p WHERE p.id = d.id)
  AND NOT EXISTS (SELECT 1 FROM usuarios u WHERE u.id_persona = d.id)
  AND NOT EXISTS (SELECT 1 FROM usuarios u WHERE lower(u.username) = d.username);

-- Lista del grupo: los 9 alumnos nuevos y hasta 21 alumnos conservados del plantel.
CREATE TEMP TABLE demo_lista ON COMMIT DROP AS
SELECT id FROM demo_alumnos_nuevos d
WHERE EXISTS (SELECT 1 FROM alumnos a WHERE a.id = d.id)
UNION
SELECT id FROM (
    SELECT p.id
    FROM personas p
    JOIN demo_alumnos_conservados c ON c.id = p.id
    WHERE p.id_plantel = (SELECT id FROM demo_plantel)
      AND p.activo
      AND p.id NOT IN (SELECT id FROM demo_alumnos_nuevos WHERE id IS NOT NULL)
    ORDER BY p.apellido_paterno, p.nombre, p.id
    LIMIT 21
) extra;

-- 6. Grupos de ana.martinez, uno por materia -----------------------------------
CREATE TEMP TABLE demo_materias (clave TEXT, id TEXT, nombre TEXT, prefijo TEXT, dificultad NUMERIC) ON COMMIT DROP;
INSERT INTO demo_materias VALUES
    ('CINT', md5('demo-materia-CINT')::uuid::text, 'Cálculo Integral', 'CINT2', -0.06),
    ('POO', md5('demo-materia-POO')::uuid::text, 'Programación Orientada a Objetos', 'POO2', 0.05),
    ('CONT', md5('demo-materia-CONT')::uuid::text, 'Contabilidad Financiera', 'CONT2', 0.03),
    ('QUIM', md5('demo-materia-QUIM')::uuid::text, 'Química', 'QUIM2', -0.02),
    ('ALGL', md5('demo-materia-ALGL')::uuid::text, 'Álgebra Lineal', 'ALGL2', -0.04),
    ('PEST', md5('demo-materia-PEST')::uuid::text, 'Probabilidad y Estadística', 'PEST2', 0);

INSERT INTO grupo (id, clave_grupo, nombre, id_docente, id_materia, id_plantel, activo, id_periodo)
SELECT md5('demo-grupo-' || m.clave)::uuid::text,
       m.prefijo || '-' || pl.prefijo || '-A',
       m.nombre,
       d.id,
       m.id,
       pl.id,
       TRUE,
       pe.id
FROM demo_materias m
CROSS JOIN demo_docente d
CROSS JOIN demo_plantel pl
CROSS JOIN demo_periodo pe
WHERE pe.id IS NOT NULL;

INSERT INTO grupos_alumnos (id_grupo, id_alumno)
SELECT g.id, l.id
FROM grupo g
CROSS JOIN demo_lista l;

-- Copia del currículo de la materia al grupo (igual que al crear un grupo).
INSERT INTO unidad_grupo (id, nombre, id_materia, id_grupo, id_unidad_origen, activo, orden)
SELECT md5('demo-ug-' || g.id || u.id)::uuid::text, u.detalles, g.id_materia, g.id, u.id, TRUE, u.orden
FROM grupo g
JOIN unidad u ON u.id_materia = g.id_materia;

INSERT INTO tema_grupo (id, clave, nombre, id_unidad_grupo, id_tema_origen, activo, orden)
SELECT md5('demo-tg-' || ug.id || t.id)::uuid::text, NULL, t.detalles, ug.id, t.id, TRUE, t.orden
FROM unidad_grupo ug
JOIN tema t ON t.id_unidad = ug.id_unidad_origen;

INSERT INTO concepto_grupo (id, nombre, id_tema_grupo, id_concepto_origen, activo)
SELECT md5('demo-cg-' || tg.id || c.id)::uuid::text, c.detalles, tg.id, c.id, TRUE
FROM tema_grupo tg
JOIN concepto c ON c.id_tema = tg.id_tema_origen;

-- 7. Preguntas, opciones y quizzes ---------------------------------------------
INSERT INTO pregunta (id, descripcion, id_concepto, activo) VALUES
    (md5('demo-pregunta-CINT-1')::uuid::text, '¿Cuál es el valor de la suma de i, desde i = 1 hasta i = 4?', md5('demo-concepto-CINT-Notación sumatoria')::uuid::text, TRUE),
    (md5('demo-pregunta-CINT-2')::uuid::text, '¿Qué aproxima una suma de Riemann?', md5('demo-concepto-CINT-Sumas de Riemann')::uuid::text, TRUE),
    (md5('demo-pregunta-CINT-3')::uuid::text, 'La integral definida es el límite de las sumas de Riemann cuando:', md5('demo-concepto-CINT-Definición de integral definida')::uuid::text, TRUE),
    (md5('demo-pregunta-CINT-4')::uuid::text, '¿Cuánto vale la integral de f(x) desde a hasta a?', md5('demo-concepto-CINT-Propiedades de la integral definida')::uuid::text, TRUE),
    (md5('demo-pregunta-CINT-5')::uuid::text, 'Una función F es primitiva de f cuando:', md5('demo-concepto-CINT-Función primitiva')::uuid::text, TRUE),
    (md5('demo-pregunta-CINT-6')::uuid::text, 'Según el teorema fundamental del cálculo, la integral de f(x) de a a b es igual a:', md5('demo-concepto-CINT-Teorema fundamental del cálculo')::uuid::text, TRUE),
    (md5('demo-pregunta-CINT-7')::uuid::text, '¿Qué representa la constante C en una integral indefinida?', md5('demo-concepto-CINT-Definición de integral indefinida')::uuid::text, TRUE),
    (md5('demo-pregunta-CINT-8')::uuid::text, '¿Cuál es la integral de x² dx?', md5('demo-concepto-CINT-Integrales directas')::uuid::text, TRUE),
    (md5('demo-pregunta-CINT-9')::uuid::text, 'Para integrar 2x · cos(x²) dx conviene usar:', md5('demo-concepto-CINT-Cambio de variable')::uuid::text, TRUE),
    (md5('demo-pregunta-CINT-10')::uuid::text, 'La fórmula de integración por partes es:', md5('demo-concepto-CINT-Integración por partes')::uuid::text, TRUE),
    (md5('demo-pregunta-CINT-11')::uuid::text, 'El método de fracciones parciales se aplica para integrar:', md5('demo-concepto-CINT-Fracciones parciales')::uuid::text, TRUE),
    (md5('demo-pregunta-CINT-12')::uuid::text, 'Para integrar √(1 − x²) dx se propone la sustitución:', md5('demo-concepto-CINT-Sustitución trigonométrica')::uuid::text, TRUE),
    (md5('demo-pregunta-CINT-13')::uuid::text, '¿Cuál es el área bajo la recta y = x entre x = 0 y x = 2?', md5('demo-concepto-CINT-Área bajo la curva')::uuid::text, TRUE),
    (md5('demo-pregunta-CINT-14')::uuid::text, 'Si f(x) ≥ g(x) en [a, b], el área entre ambas curvas se calcula con:', md5('demo-concepto-CINT-Área entre curvas')::uuid::text, TRUE),
    (md5('demo-pregunta-CINT-15')::uuid::text, 'La longitud de la curva y = f(x) en [a, b] se calcula con:', md5('demo-concepto-CINT-Longitud de curvas')::uuid::text, TRUE),
    (md5('demo-pregunta-CINT-16')::uuid::text, 'Con el método de discos, el volumen al girar y = f(x) sobre el eje x es:', md5('demo-concepto-CINT-Volúmenes de sólidos de revolución')::uuid::text, TRUE),
    (md5('demo-pregunta-CINT-17')::uuid::text, 'Una integral es impropia cuando:', md5('demo-concepto-CINT-Integrales impropias')::uuid::text, TRUE),
    (md5('demo-pregunta-CINT-18')::uuid::text, '¿Cuál es el valor de la integral de 1/x² desde 1 hasta infinito?', md5('demo-concepto-CINT-Integrales impropias')::uuid::text, TRUE),
    (md5('demo-pregunta-POO-1')::uuid::text, 'En programación orientada a objetos, un objeto es:', md5('demo-concepto-POO-Clases y objetos')::uuid::text, TRUE),
    (md5('demo-pregunta-POO-2')::uuid::text, 'Una clase se puede describir como:', md5('demo-concepto-POO-Clases y objetos')::uuid::text, TRUE),
    (md5('demo-pregunta-POO-3')::uuid::text, 'La abstracción consiste en:', md5('demo-concepto-POO-Abstracción')::uuid::text, TRUE),
    (md5('demo-pregunta-POO-4')::uuid::text, 'El encapsulamiento busca:', md5('demo-concepto-POO-Encapsulamiento')::uuid::text, TRUE),
    (md5('demo-pregunta-POO-5')::uuid::text, 'En un diagrama de clases UML, el símbolo "-" antes de un atributo indica:', md5('demo-concepto-POO-Diagrama de clases')::uuid::text, TRUE),
    (md5('demo-pregunta-POO-6')::uuid::text, 'En UML, una flecha con punta de triángulo hueco representa:', md5('demo-concepto-POO-Diagrama de clases')::uuid::text, TRUE),
    (md5('demo-pregunta-POO-7')::uuid::text, 'Los atributos de una clase representan:', md5('demo-concepto-POO-Atributos y métodos')::uuid::text, TRUE),
    (md5('demo-pregunta-POO-8')::uuid::text, 'En Java, ¿qué modificador restringe el acceso a la propia clase?', md5('demo-concepto-POO-Modificadores de acceso')::uuid::text, TRUE),
    (md5('demo-pregunta-POO-9')::uuid::text, 'En Java, ¿qué palabra reservada crea una nueva instancia?', md5('demo-concepto-POO-Instanciación de una clase')::uuid::text, TRUE),
    (md5('demo-pregunta-POO-10')::uuid::text, 'La referencia this apunta a:', md5('demo-concepto-POO-Referencia this')::uuid::text, TRUE),
    (md5('demo-pregunta-POO-11')::uuid::text, 'Un constructor se caracteriza porque:', md5('demo-concepto-POO-Constructores')::uuid::text, TRUE),
    (md5('demo-pregunta-POO-12')::uuid::text, 'La sobrecarga de métodos permite:', md5('demo-concepto-POO-Sobrecarga de métodos')::uuid::text, TRUE),
    (md5('demo-pregunta-POO-13')::uuid::text, 'En Java, ¿qué palabra indica que una clase hereda de otra?', md5('demo-concepto-POO-Clase base y clase derivada')::uuid::text, TRUE),
    (md5('demo-pregunta-POO-14')::uuid::text, 'Java no permite herencia múltiple de clases, pero la simula mediante:', md5('demo-concepto-POO-Herencia simple y múltiple')::uuid::text, TRUE),
    (md5('demo-pregunta-POO-15')::uuid::text, 'La palabra reservada super se usa para:', md5('demo-concepto-POO-Referencia super')::uuid::text, TRUE),
    (md5('demo-pregunta-POO-16')::uuid::text, 'Al crear un objeto de una clase derivada, primero se ejecuta:', md5('demo-concepto-POO-Constructores en clases derivadas')::uuid::text, TRUE),
    (md5('demo-pregunta-POO-17')::uuid::text, 'La sobrescritura (override) consiste en:', md5('demo-concepto-POO-Sobrescritura de métodos')::uuid::text, TRUE),
    (md5('demo-pregunta-POO-18')::uuid::text, 'Una clase derivada puede usar directamente de su clase base:', md5('demo-concepto-POO-Herencia simple y múltiple')::uuid::text, TRUE),
    (md5('demo-pregunta-CONT-1')::uuid::text, 'La contabilidad es una técnica que:', md5('demo-concepto-CONT-Definición de contabilidad')::uuid::text, TRUE),
    (md5('demo-pregunta-CONT-2')::uuid::text, 'El objetivo principal de la información financiera es:', md5('demo-concepto-CONT-Objetivo de la información financiera')::uuid::text, TRUE),
    (md5('demo-pregunta-CONT-3')::uuid::text, '¿Cuál de los siguientes es un usuario externo de la información financiera?', md5('demo-concepto-CONT-Usuarios de la información financiera')::uuid::text, TRUE),
    (md5('demo-pregunta-CONT-4')::uuid::text, 'Una característica cualitativa de la información financiera es:', md5('demo-concepto-CONT-Usuarios de la información financiera')::uuid::text, TRUE),
    (md5('demo-pregunta-CONT-5')::uuid::text, 'Una sociedad anónima es una entidad:', md5('demo-concepto-CONT-Tipos de entidades')::uuid::text, TRUE),
    (md5('demo-pregunta-CONT-6')::uuid::text, 'Una asociación civil se considera una entidad:', md5('demo-concepto-CONT-Tipos de entidades')::uuid::text, TRUE),
    (md5('demo-pregunta-CONT-7')::uuid::text, 'La ecuación del balance general es:', md5('demo-concepto-CONT-Activo, pasivo y capital')::uuid::text, TRUE),
    (md5('demo-pregunta-CONT-8')::uuid::text, '¿Cuál de las siguientes cuentas es un activo circulante?', md5('demo-concepto-CONT-Clasificación del activo')::uuid::text, TRUE),
    (md5('demo-pregunta-CONT-9')::uuid::text, 'El mobiliario y equipo de oficina se clasifica como:', md5('demo-concepto-CONT-Clasificación del activo')::uuid::text, TRUE),
    (md5('demo-pregunta-CONT-10')::uuid::text, 'Un préstamo bancario que se pagará en seis meses es:', md5('demo-concepto-CONT-Activo, pasivo y capital')::uuid::text, TRUE),
    (md5('demo-pregunta-CONT-11')::uuid::text, 'El estado de resultados muestra:', md5('demo-concepto-CONT-Ingresos y egresos')::uuid::text, TRUE),
    (md5('demo-pregunta-CONT-12')::uuid::text, 'Si las ventas netas son $500,000, el costo de ventas $300,000 y los gastos de operación $120,000, la utilidad de operación es:', md5('demo-concepto-CONT-Utilidad de operación')::uuid::text, TRUE),
    (md5('demo-pregunta-CONT-13')::uuid::text, 'Los elementos de una cuenta son:', md5('demo-concepto-CONT-Elementos de la cuenta')::uuid::text, TRUE),
    (md5('demo-pregunta-CONT-14')::uuid::text, 'Un aumento en una cuenta de activo se registra con un:', md5('demo-concepto-CONT-Cargo y abono')::uuid::text, TRUE),
    (md5('demo-pregunta-CONT-15')::uuid::text, 'Un aumento en una cuenta de pasivo se registra con un:', md5('demo-concepto-CONT-Cargo y abono')::uuid::text, TRUE),
    (md5('demo-pregunta-CONT-16')::uuid::text, 'Según la partida doble, en todo asiento contable:', md5('demo-concepto-CONT-Partida doble')::uuid::text, TRUE),
    (md5('demo-pregunta-CONT-17')::uuid::text, 'Cuando los cargos de una cuenta superan a sus abonos, la cuenta tiene saldo:', md5('demo-concepto-CONT-Elementos de la cuenta')::uuid::text, TRUE),
    (md5('demo-pregunta-CONT-18')::uuid::text, 'Al pagar en efectivo una deuda con proveedores:', md5('demo-concepto-CONT-Cargo y abono')::uuid::text, TRUE),
    (md5('demo-pregunta-QUIM-1')::uuid::text, '¿Qué partícula subatómica tiene carga negativa?', md5('demo-concepto-QUIM-Partículas subatómicas')::uuid::text, TRUE),
    (md5('demo-pregunta-QUIM-2')::uuid::text, 'El número atómico de un elemento indica:', md5('demo-concepto-QUIM-Partículas subatómicas')::uuid::text, TRUE),
    (md5('demo-pregunta-QUIM-3')::uuid::text, 'Según el modelo de Bohr, un electrón emite energía cuando:', md5('demo-concepto-QUIM-Modelo atómico de Bohr')::uuid::text, TRUE),
    (md5('demo-pregunta-QUIM-4')::uuid::text, 'El número cuántico principal (n) indica:', md5('demo-concepto-QUIM-Números cuánticos')::uuid::text, TRUE),
    (md5('demo-pregunta-QUIM-5')::uuid::text, 'El principio de exclusión de Pauli establece que:', md5('demo-concepto-QUIM-Principio de exclusión de Pauli')::uuid::text, TRUE),
    (md5('demo-pregunta-QUIM-6')::uuid::text, '¿Cuál es la configuración electrónica del oxígeno (Z = 8)?', md5('demo-concepto-QUIM-Principio de Aufbau')::uuid::text, TRUE),
    (md5('demo-pregunta-QUIM-7')::uuid::text, 'En la tabla periódica, las filas horizontales se llaman:', md5('demo-concepto-QUIM-Grupos y periodos')::uuid::text, TRUE),
    (md5('demo-pregunta-QUIM-8')::uuid::text, 'Los elementos del grupo 18 se conocen como:', md5('demo-concepto-QUIM-Grupos y periodos')::uuid::text, TRUE),
    (md5('demo-pregunta-QUIM-9')::uuid::text, 'En un mismo periodo, el radio atómico:', md5('demo-concepto-QUIM-Radio atómico')::uuid::text, TRUE),
    (md5('demo-pregunta-QUIM-10')::uuid::text, 'La energía de ionización es la energía necesaria para:', md5('demo-concepto-QUIM-Energía de ionización')::uuid::text, TRUE),
    (md5('demo-pregunta-QUIM-11')::uuid::text, '¿Cuál es el elemento más electronegativo?', md5('demo-concepto-QUIM-Electronegatividad')::uuid::text, TRUE),
    (md5('demo-pregunta-QUIM-12')::uuid::text, '¿Cuál de estos elementos es un metal pesado contaminante?', md5('demo-concepto-QUIM-Elementos contaminantes')::uuid::text, TRUE),
    (md5('demo-pregunta-QUIM-13')::uuid::text, 'La regla del octeto establece que los átomos tienden a:', md5('demo-concepto-QUIM-Regla del octeto')::uuid::text, TRUE),
    (md5('demo-pregunta-QUIM-14')::uuid::text, 'Un enlace covalente se forma cuando dos átomos:', md5('demo-concepto-QUIM-Enlace covalente')::uuid::text, TRUE),
    (md5('demo-pregunta-QUIM-15')::uuid::text, 'La molécula de hidrógeno (H₂) presenta un enlace:', md5('demo-concepto-QUIM-Enlace covalente polar y no polar')::uuid::text, TRUE),
    (md5('demo-pregunta-QUIM-16')::uuid::text, 'El enlace iónico se presenta entre:', md5('demo-concepto-QUIM-Formación del enlace iónico')::uuid::text, TRUE),
    (md5('demo-pregunta-QUIM-17')::uuid::text, '¿Cuál de estos compuestos tiene enlace iónico?', md5('demo-concepto-QUIM-Formación del enlace iónico')::uuid::text, TRUE),
    (md5('demo-pregunta-QUIM-18')::uuid::text, 'En la molécula de agua, el enlace O–H es:', md5('demo-concepto-QUIM-Enlace covalente polar y no polar')::uuid::text, TRUE),
    (md5('demo-pregunta-ALGL-1')::uuid::text, '¿Cuánto vale i²?', md5('demo-concepto-ALGL-Definición de número complejo')::uuid::text, TRUE),
    (md5('demo-pregunta-ALGL-2')::uuid::text, '¿Cuál es el resultado de (2 + 3i) + (1 − i)?', md5('demo-concepto-ALGL-Operaciones con números complejos')::uuid::text, TRUE),
    (md5('demo-pregunta-ALGL-3')::uuid::text, 'El conjugado de 4 − 5i es:', md5('demo-concepto-ALGL-Operaciones con números complejos')::uuid::text, TRUE),
    (md5('demo-pregunta-ALGL-4')::uuid::text, 'El módulo del número complejo 3 + 4i es:', md5('demo-concepto-ALGL-Módulo y argumento')::uuid::text, TRUE),
    (md5('demo-pregunta-ALGL-5')::uuid::text, 'La forma polar de un número complejo se expresa mediante:', md5('demo-concepto-ALGL-Módulo y argumento')::uuid::text, TRUE),
    (md5('demo-pregunta-ALGL-6')::uuid::text, 'El teorema de De Moivre se utiliza para:', md5('demo-concepto-ALGL-Teorema de De Moivre')::uuid::text, TRUE),
    (md5('demo-pregunta-ALGL-7')::uuid::text, 'Para multiplicar una matriz A de orden m × n por una matriz B, B debe tener:', md5('demo-concepto-ALGL-Operaciones con matrices')::uuid::text, TRUE),
    (md5('demo-pregunta-ALGL-8')::uuid::text, 'La matriz identidad tiene:', md5('demo-concepto-ALGL-Operaciones con matrices')::uuid::text, TRUE),
    (md5('demo-pregunta-ALGL-9')::uuid::text, 'Una matriz cuadrada tiene inversa si su determinante es:', md5('demo-concepto-ALGL-Matriz inversa')::uuid::text, TRUE),
    (md5('demo-pregunta-ALGL-10')::uuid::text, '¿Cuál es el determinante de la matriz [[2, 1], [4, 3]]?', md5('demo-concepto-ALGL-Cálculo de determinantes')::uuid::text, TRUE),
    (md5('demo-pregunta-ALGL-11')::uuid::text, 'Si se intercambian dos filas de una matriz, su determinante:', md5('demo-concepto-ALGL-Propiedades de los determinantes')::uuid::text, TRUE),
    (md5('demo-pregunta-ALGL-12')::uuid::text, 'Si una matriz tiene una fila de ceros, su determinante es:', md5('demo-concepto-ALGL-Propiedades de los determinantes')::uuid::text, TRUE),
    (md5('demo-pregunta-ALGL-13')::uuid::text, 'Un sistema de ecuaciones con infinitas soluciones se llama:', md5('demo-concepto-ALGL-Tipos de solución')::uuid::text, TRUE),
    (md5('demo-pregunta-ALGL-14')::uuid::text, 'Geométricamente, dos rectas paralelas distintas representan un sistema:', md5('demo-concepto-ALGL-Tipos de solución')::uuid::text, TRUE),
    (md5('demo-pregunta-ALGL-15')::uuid::text, 'El método de Gauss-Jordan lleva la matriz aumentada a la forma:', md5('demo-concepto-ALGL-Método de Gauss-Jordan')::uuid::text, TRUE),
    (md5('demo-pregunta-ALGL-16')::uuid::text, '¿Cuál es la solución del sistema x + y = 5, x − y = 1?', md5('demo-concepto-ALGL-Método de Gauss-Jordan')::uuid::text, TRUE),
    (md5('demo-pregunta-ALGL-17')::uuid::text, 'La regla de Cramer solo se puede aplicar cuando la matriz de coeficientes:', md5('demo-concepto-ALGL-Regla de Cramer')::uuid::text, TRUE),
    (md5('demo-pregunta-ALGL-18')::uuid::text, 'En la regla de Cramer, la matriz que se usa para calcular x se obtiene al:', md5('demo-concepto-ALGL-Regla de Cramer')::uuid::text, TRUE),
    (md5('demo-pregunta-PEST-1')::uuid::text, 'En estadística, una muestra es:', md5('demo-concepto-PEST-Población y muestra')::uuid::text, TRUE),
    (md5('demo-pregunta-PEST-2')::uuid::text, '¿Cuál es la media de los datos 4, 6, 8 y 10?', md5('demo-concepto-PEST-Media aritmética')::uuid::text, TRUE),
    (md5('demo-pregunta-PEST-3')::uuid::text, '¿Cuál es la mediana de los datos 3, 7, 9, 12 y 15?', md5('demo-concepto-PEST-Mediana y moda')::uuid::text, TRUE),
    (md5('demo-pregunta-PEST-4')::uuid::text, '¿Cuál es la moda de los datos 2, 3, 3, 5, 7, 3 y 8?', md5('demo-concepto-PEST-Mediana y moda')::uuid::text, TRUE),
    (md5('demo-pregunta-PEST-5')::uuid::text, 'La desviación estándar es:', md5('demo-concepto-PEST-Varianza y desviación estándar')::uuid::text, TRUE),
    (md5('demo-pregunta-PEST-6')::uuid::text, 'Un histograma representa:', md5('demo-concepto-PEST-Histogramas')::uuid::text, TRUE),
    (md5('demo-pregunta-PEST-7')::uuid::text, '¿De cuántas formas se pueden ordenar 4 libros distintos en un estante?', md5('demo-concepto-PEST-Permutaciones')::uuid::text, TRUE),
    (md5('demo-pregunta-PEST-8')::uuid::text, '¿Cuántos comités de 2 personas se pueden formar con 5 personas?', md5('demo-concepto-PEST-Combinaciones')::uuid::text, TRUE),
    (md5('demo-pregunta-PEST-9')::uuid::text, 'Al lanzar dos monedas, ¿cuántos resultados tiene el espacio muestral?', md5('demo-concepto-PEST-Espacio muestral y eventos')::uuid::text, TRUE),
    (md5('demo-pregunta-PEST-10')::uuid::text, '¿Cuál es la probabilidad de obtener un número par al lanzar un dado?', md5('demo-concepto-PEST-Espacio muestral y eventos')::uuid::text, TRUE),
    (md5('demo-pregunta-PEST-11')::uuid::text, 'La probabilidad condicional P(A|B) se calcula como:', md5('demo-concepto-PEST-Probabilidad condicional')::uuid::text, TRUE),
    (md5('demo-pregunta-PEST-12')::uuid::text, 'El teorema de Bayes permite:', md5('demo-concepto-PEST-Regla de Bayes')::uuid::text, TRUE),
    (md5('demo-pregunta-PEST-13')::uuid::text, 'El valor esperado de una variable aleatoria discreta es:', md5('demo-concepto-PEST-Valor esperado')::uuid::text, TRUE),
    (md5('demo-pregunta-PEST-14')::uuid::text, '¿Cuál es el valor esperado al lanzar un dado justo?', md5('demo-concepto-PEST-Valor esperado')::uuid::text, TRUE),
    (md5('demo-pregunta-PEST-15')::uuid::text, 'La varianza de una variable aleatoria mide:', md5('demo-concepto-PEST-Varianza de una variable discreta')::uuid::text, TRUE),
    (md5('demo-pregunta-PEST-16')::uuid::text, 'En una variable aleatoria continua, la probabilidad de un valor puntual P(X = a) es:', md5('demo-concepto-PEST-Función de densidad')::uuid::text, TRUE),
    (md5('demo-pregunta-PEST-17')::uuid::text, 'El área total bajo una función de densidad de probabilidad es igual a:', md5('demo-concepto-PEST-Función de densidad')::uuid::text, TRUE),
    (md5('demo-pregunta-PEST-18')::uuid::text, 'La función de distribución acumulada F(x) representa:', md5('demo-concepto-PEST-Función de distribución acumulada')::uuid::text, TRUE);

INSERT INTO opciones (id, descripcion, es_correcta, id_pregunta) VALUES
    (md5('demo-pregunta-CINT-1-A')::uuid::text, '10', TRUE, md5('demo-pregunta-CINT-1')::uuid::text),
    (md5('demo-pregunta-CINT-1-B')::uuid::text, '4', FALSE, md5('demo-pregunta-CINT-1')::uuid::text),
    (md5('demo-pregunta-CINT-1-C')::uuid::text, '16', FALSE, md5('demo-pregunta-CINT-1')::uuid::text),
    (md5('demo-pregunta-CINT-1-D')::uuid::text, '24', FALSE, md5('demo-pregunta-CINT-1')::uuid::text),
    (md5('demo-pregunta-CINT-2-A')::uuid::text, 'El área bajo la curva mediante rectángulos', TRUE, md5('demo-pregunta-CINT-2')::uuid::text),
    (md5('demo-pregunta-CINT-2-B')::uuid::text, 'La pendiente de la recta tangente', FALSE, md5('demo-pregunta-CINT-2')::uuid::text),
    (md5('demo-pregunta-CINT-2-C')::uuid::text, 'El valor máximo de la función', FALSE, md5('demo-pregunta-CINT-2')::uuid::text),
    (md5('demo-pregunta-CINT-2-D')::uuid::text, 'La longitud de la curva', FALSE, md5('demo-pregunta-CINT-2')::uuid::text),
    (md5('demo-pregunta-CINT-3-A')::uuid::text, 'El número de subintervalos tiende a infinito', TRUE, md5('demo-pregunta-CINT-3')::uuid::text),
    (md5('demo-pregunta-CINT-3-B')::uuid::text, 'La función tiende a cero', FALSE, md5('demo-pregunta-CINT-3')::uuid::text),
    (md5('demo-pregunta-CINT-3-C')::uuid::text, 'El intervalo se vuelve negativo', FALSE, md5('demo-pregunta-CINT-3')::uuid::text),
    (md5('demo-pregunta-CINT-3-D')::uuid::text, 'La derivada es constante', FALSE, md5('demo-pregunta-CINT-3')::uuid::text),
    (md5('demo-pregunta-CINT-4-A')::uuid::text, '0', TRUE, md5('demo-pregunta-CINT-4')::uuid::text),
    (md5('demo-pregunta-CINT-4-B')::uuid::text, 'f(a)', FALSE, md5('demo-pregunta-CINT-4')::uuid::text),
    (md5('demo-pregunta-CINT-4-C')::uuid::text, '1', FALSE, md5('demo-pregunta-CINT-4')::uuid::text),
    (md5('demo-pregunta-CINT-4-D')::uuid::text, 'a · f(a)', FALSE, md5('demo-pregunta-CINT-4')::uuid::text),
    (md5('demo-pregunta-CINT-5-A')::uuid::text, 'F''(x) = f(x)', TRUE, md5('demo-pregunta-CINT-5')::uuid::text),
    (md5('demo-pregunta-CINT-5-B')::uuid::text, 'F(x) = f''(x)', FALSE, md5('demo-pregunta-CINT-5')::uuid::text),
    (md5('demo-pregunta-CINT-5-C')::uuid::text, 'F(x) · f(x) = 1', FALSE, md5('demo-pregunta-CINT-5')::uuid::text),
    (md5('demo-pregunta-CINT-5-D')::uuid::text, 'F(x) = f(x) + x', FALSE, md5('demo-pregunta-CINT-5')::uuid::text),
    (md5('demo-pregunta-CINT-6-A')::uuid::text, 'F(b) − F(a)', TRUE, md5('demo-pregunta-CINT-6')::uuid::text),
    (md5('demo-pregunta-CINT-6-B')::uuid::text, 'F(a) − F(b)', FALSE, md5('demo-pregunta-CINT-6')::uuid::text),
    (md5('demo-pregunta-CINT-6-C')::uuid::text, 'f(b) − f(a)', FALSE, md5('demo-pregunta-CINT-6')::uuid::text),
    (md5('demo-pregunta-CINT-6-D')::uuid::text, 'F(b) + F(a)', FALSE, md5('demo-pregunta-CINT-6')::uuid::text),
    (md5('demo-pregunta-CINT-7-A')::uuid::text, 'La familia de primitivas que difieren en una constante', TRUE, md5('demo-pregunta-CINT-7')::uuid::text),
    (md5('demo-pregunta-CINT-7-B')::uuid::text, 'El límite superior de integración', FALSE, md5('demo-pregunta-CINT-7')::uuid::text),
    (md5('demo-pregunta-CINT-7-C')::uuid::text, 'La pendiente de la función', FALSE, md5('demo-pregunta-CINT-7')::uuid::text),
    (md5('demo-pregunta-CINT-7-D')::uuid::text, 'Un error de redondeo', FALSE, md5('demo-pregunta-CINT-7')::uuid::text),
    (md5('demo-pregunta-CINT-8-A')::uuid::text, 'x³/3 + C', TRUE, md5('demo-pregunta-CINT-8')::uuid::text),
    (md5('demo-pregunta-CINT-8-B')::uuid::text, '2x + C', FALSE, md5('demo-pregunta-CINT-8')::uuid::text),
    (md5('demo-pregunta-CINT-8-C')::uuid::text, 'x³ + C', FALSE, md5('demo-pregunta-CINT-8')::uuid::text),
    (md5('demo-pregunta-CINT-8-D')::uuid::text, '3x² + C', FALSE, md5('demo-pregunta-CINT-8')::uuid::text),
    (md5('demo-pregunta-CINT-9-A')::uuid::text, 'Cambio de variable con u = x²', TRUE, md5('demo-pregunta-CINT-9')::uuid::text),
    (md5('demo-pregunta-CINT-9-B')::uuid::text, 'Cambio de variable con u = cos x', FALSE, md5('demo-pregunta-CINT-9')::uuid::text),
    (md5('demo-pregunta-CINT-9-C')::uuid::text, 'Integración por partes con u = 2x', FALSE, md5('demo-pregunta-CINT-9')::uuid::text),
    (md5('demo-pregunta-CINT-9-D')::uuid::text, 'Fracciones parciales', FALSE, md5('demo-pregunta-CINT-9')::uuid::text),
    (md5('demo-pregunta-CINT-10-A')::uuid::text, '∫u dv = uv − ∫v du', TRUE, md5('demo-pregunta-CINT-10')::uuid::text),
    (md5('demo-pregunta-CINT-10-B')::uuid::text, '∫u dv = uv + ∫v du', FALSE, md5('demo-pregunta-CINT-10')::uuid::text),
    (md5('demo-pregunta-CINT-10-C')::uuid::text, '∫u dv = u'' · v''', FALSE, md5('demo-pregunta-CINT-10')::uuid::text),
    (md5('demo-pregunta-CINT-10-D')::uuid::text, '∫u dv = ∫u · ∫v', FALSE, md5('demo-pregunta-CINT-10')::uuid::text),
    (md5('demo-pregunta-CINT-11-A')::uuid::text, 'Cocientes de polinomios', TRUE, md5('demo-pregunta-CINT-11')::uuid::text),
    (md5('demo-pregunta-CINT-11-B')::uuid::text, 'Funciones exponenciales', FALSE, md5('demo-pregunta-CINT-11')::uuid::text),
    (md5('demo-pregunta-CINT-11-C')::uuid::text, 'Raíces de constantes', FALSE, md5('demo-pregunta-CINT-11')::uuid::text),
    (md5('demo-pregunta-CINT-11-D')::uuid::text, 'Funciones trigonométricas inversas', FALSE, md5('demo-pregunta-CINT-11')::uuid::text),
    (md5('demo-pregunta-CINT-12-A')::uuid::text, 'x = sen θ', TRUE, md5('demo-pregunta-CINT-12')::uuid::text),
    (md5('demo-pregunta-CINT-12-B')::uuid::text, 'x = tan θ', FALSE, md5('demo-pregunta-CINT-12')::uuid::text),
    (md5('demo-pregunta-CINT-12-C')::uuid::text, 'x = sec θ', FALSE, md5('demo-pregunta-CINT-12')::uuid::text),
    (md5('demo-pregunta-CINT-12-D')::uuid::text, 'x = e^θ', FALSE, md5('demo-pregunta-CINT-12')::uuid::text),
    (md5('demo-pregunta-CINT-13-A')::uuid::text, '2', TRUE, md5('demo-pregunta-CINT-13')::uuid::text),
    (md5('demo-pregunta-CINT-13-B')::uuid::text, '4', FALSE, md5('demo-pregunta-CINT-13')::uuid::text),
    (md5('demo-pregunta-CINT-13-C')::uuid::text, '1', FALSE, md5('demo-pregunta-CINT-13')::uuid::text),
    (md5('demo-pregunta-CINT-13-D')::uuid::text, '8', FALSE, md5('demo-pregunta-CINT-13')::uuid::text),
    (md5('demo-pregunta-CINT-14-A')::uuid::text, '∫ (f(x) − g(x)) dx', TRUE, md5('demo-pregunta-CINT-14')::uuid::text),
    (md5('demo-pregunta-CINT-14-B')::uuid::text, '∫ (g(x) − f(x)) dx', FALSE, md5('demo-pregunta-CINT-14')::uuid::text),
    (md5('demo-pregunta-CINT-14-C')::uuid::text, '∫ f(x) · g(x) dx', FALSE, md5('demo-pregunta-CINT-14')::uuid::text),
    (md5('demo-pregunta-CINT-14-D')::uuid::text, '(f − g)(b − a)', FALSE, md5('demo-pregunta-CINT-14')::uuid::text),
    (md5('demo-pregunta-CINT-15-A')::uuid::text, '∫ √(1 + (f''(x))²) dx', TRUE, md5('demo-pregunta-CINT-15')::uuid::text),
    (md5('demo-pregunta-CINT-15-B')::uuid::text, '∫ f''(x) dx', FALSE, md5('demo-pregunta-CINT-15')::uuid::text),
    (md5('demo-pregunta-CINT-15-C')::uuid::text, '∫ (f(x))² dx', FALSE, md5('demo-pregunta-CINT-15')::uuid::text),
    (md5('demo-pregunta-CINT-15-D')::uuid::text, '∫ √f(x) dx', FALSE, md5('demo-pregunta-CINT-15')::uuid::text),
    (md5('demo-pregunta-CINT-16-A')::uuid::text, 'π ∫ (f(x))² dx', TRUE, md5('demo-pregunta-CINT-16')::uuid::text),
    (md5('demo-pregunta-CINT-16-B')::uuid::text, '2π ∫ f(x) dx', FALSE, md5('demo-pregunta-CINT-16')::uuid::text),
    (md5('demo-pregunta-CINT-16-C')::uuid::text, '∫ f(x) dx', FALSE, md5('demo-pregunta-CINT-16')::uuid::text),
    (md5('demo-pregunta-CINT-16-D')::uuid::text, 'π ∫ f(x) dx', FALSE, md5('demo-pregunta-CINT-16')::uuid::text),
    (md5('demo-pregunta-CINT-17-A')::uuid::text, 'Su intervalo es infinito o la función no está acotada en él', TRUE, md5('demo-pregunta-CINT-17')::uuid::text),
    (md5('demo-pregunta-CINT-17-B')::uuid::text, 'La función es un polinomio', FALSE, md5('demo-pregunta-CINT-17')::uuid::text),
    (md5('demo-pregunta-CINT-17-C')::uuid::text, 'Su resultado es negativo', FALSE, md5('demo-pregunta-CINT-17')::uuid::text),
    (md5('demo-pregunta-CINT-17-D')::uuid::text, 'La función no tiene primitiva', FALSE, md5('demo-pregunta-CINT-17')::uuid::text),
    (md5('demo-pregunta-CINT-18-A')::uuid::text, '1', TRUE, md5('demo-pregunta-CINT-18')::uuid::text),
    (md5('demo-pregunta-CINT-18-B')::uuid::text, 'Diverge', FALSE, md5('demo-pregunta-CINT-18')::uuid::text),
    (md5('demo-pregunta-CINT-18-C')::uuid::text, '0', FALSE, md5('demo-pregunta-CINT-18')::uuid::text),
    (md5('demo-pregunta-CINT-18-D')::uuid::text, '1/2', FALSE, md5('demo-pregunta-CINT-18')::uuid::text),
    (md5('demo-pregunta-POO-1-A')::uuid::text, 'Una instancia de una clase', TRUE, md5('demo-pregunta-POO-1')::uuid::text),
    (md5('demo-pregunta-POO-1-B')::uuid::text, 'Un tipo de dato primitivo', FALSE, md5('demo-pregunta-POO-1')::uuid::text),
    (md5('demo-pregunta-POO-1-C')::uuid::text, 'Un archivo de código fuente', FALSE, md5('demo-pregunta-POO-1')::uuid::text),
    (md5('demo-pregunta-POO-1-D')::uuid::text, 'Una variable global', FALSE, md5('demo-pregunta-POO-1')::uuid::text),
    (md5('demo-pregunta-POO-2-A')::uuid::text, 'Una plantilla que define atributos y comportamiento', TRUE, md5('demo-pregunta-POO-2')::uuid::text),
    (md5('demo-pregunta-POO-2-B')::uuid::text, 'Un objeto ya creado en memoria', FALSE, md5('demo-pregunta-POO-2')::uuid::text),
    (md5('demo-pregunta-POO-2-C')::uuid::text, 'Un método estático', FALSE, md5('demo-pregunta-POO-2')::uuid::text),
    (md5('demo-pregunta-POO-2-D')::uuid::text, 'Una tabla de base de datos', FALSE, md5('demo-pregunta-POO-2')::uuid::text),
    (md5('demo-pregunta-POO-3-A')::uuid::text, 'Representar solo las características esenciales de una entidad', TRUE, md5('demo-pregunta-POO-3')::uuid::text),
    (md5('demo-pregunta-POO-3-B')::uuid::text, 'Ocultar el código fuente del programa', FALSE, md5('demo-pregunta-POO-3')::uuid::text),
    (md5('demo-pregunta-POO-3-C')::uuid::text, 'Copiar clases existentes', FALSE, md5('demo-pregunta-POO-3')::uuid::text),
    (md5('demo-pregunta-POO-3-D')::uuid::text, 'Eliminar métodos innecesarios', FALSE, md5('demo-pregunta-POO-3')::uuid::text),
    (md5('demo-pregunta-POO-4-A')::uuid::text, 'Ocultar el estado interno y exponerlo mediante métodos', TRUE, md5('demo-pregunta-POO-4')::uuid::text),
    (md5('demo-pregunta-POO-4-B')::uuid::text, 'Heredar de varias clases a la vez', FALSE, md5('demo-pregunta-POO-4')::uuid::text),
    (md5('demo-pregunta-POO-4-C')::uuid::text, 'Ejecutar código en paralelo', FALSE, md5('demo-pregunta-POO-4')::uuid::text),
    (md5('demo-pregunta-POO-4-D')::uuid::text, 'Convertir un tipo de dato en otro', FALSE, md5('demo-pregunta-POO-4')::uuid::text),
    (md5('demo-pregunta-POO-5-A')::uuid::text, 'Visibilidad privada', TRUE, md5('demo-pregunta-POO-5')::uuid::text),
    (md5('demo-pregunta-POO-5-B')::uuid::text, 'Visibilidad pública', FALSE, md5('demo-pregunta-POO-5')::uuid::text),
    (md5('demo-pregunta-POO-5-C')::uuid::text, 'Atributo estático', FALSE, md5('demo-pregunta-POO-5')::uuid::text),
    (md5('demo-pregunta-POO-5-D')::uuid::text, 'Atributo heredado', FALSE, md5('demo-pregunta-POO-5')::uuid::text),
    (md5('demo-pregunta-POO-6-A')::uuid::text, 'Herencia (generalización)', TRUE, md5('demo-pregunta-POO-6')::uuid::text),
    (md5('demo-pregunta-POO-6-B')::uuid::text, 'Composición', FALSE, md5('demo-pregunta-POO-6')::uuid::text),
    (md5('demo-pregunta-POO-6-C')::uuid::text, 'Dependencia', FALSE, md5('demo-pregunta-POO-6')::uuid::text),
    (md5('demo-pregunta-POO-6-D')::uuid::text, 'Asociación simple', FALSE, md5('demo-pregunta-POO-6')::uuid::text),
    (md5('demo-pregunta-POO-7-A')::uuid::text, 'El estado de sus objetos', TRUE, md5('demo-pregunta-POO-7')::uuid::text),
    (md5('demo-pregunta-POO-7-B')::uuid::text, 'Las acciones que realiza', FALSE, md5('demo-pregunta-POO-7')::uuid::text),
    (md5('demo-pregunta-POO-7-C')::uuid::text, 'Los errores del programa', FALSE, md5('demo-pregunta-POO-7')::uuid::text),
    (md5('demo-pregunta-POO-7-D')::uuid::text, 'Los archivos que utiliza', FALSE, md5('demo-pregunta-POO-7')::uuid::text),
    (md5('demo-pregunta-POO-8-A')::uuid::text, 'private', TRUE, md5('demo-pregunta-POO-8')::uuid::text),
    (md5('demo-pregunta-POO-8-B')::uuid::text, 'public', FALSE, md5('demo-pregunta-POO-8')::uuid::text),
    (md5('demo-pregunta-POO-8-C')::uuid::text, 'protected', FALSE, md5('demo-pregunta-POO-8')::uuid::text),
    (md5('demo-pregunta-POO-8-D')::uuid::text, 'static', FALSE, md5('demo-pregunta-POO-8')::uuid::text),
    (md5('demo-pregunta-POO-9-A')::uuid::text, 'new', TRUE, md5('demo-pregunta-POO-9')::uuid::text),
    (md5('demo-pregunta-POO-9-B')::uuid::text, 'class', FALSE, md5('demo-pregunta-POO-9')::uuid::text),
    (md5('demo-pregunta-POO-9-C')::uuid::text, 'this', FALSE, md5('demo-pregunta-POO-9')::uuid::text),
    (md5('demo-pregunta-POO-9-D')::uuid::text, 'extends', FALSE, md5('demo-pregunta-POO-9')::uuid::text),
    (md5('demo-pregunta-POO-10-A')::uuid::text, 'El objeto actual', TRUE, md5('demo-pregunta-POO-10')::uuid::text),
    (md5('demo-pregunta-POO-10-B')::uuid::text, 'La clase padre', FALSE, md5('demo-pregunta-POO-10')::uuid::text),
    (md5('demo-pregunta-POO-10-C')::uuid::text, 'El método main', FALSE, md5('demo-pregunta-POO-10')::uuid::text),
    (md5('demo-pregunta-POO-10-D')::uuid::text, 'Una variable local', FALSE, md5('demo-pregunta-POO-10')::uuid::text),
    (md5('demo-pregunta-POO-11-A')::uuid::text, 'Tiene el mismo nombre que la clase y no devuelve valor', TRUE, md5('demo-pregunta-POO-11')::uuid::text),
    (md5('demo-pregunta-POO-11-B')::uuid::text, 'Siempre es estático', FALSE, md5('demo-pregunta-POO-11')::uuid::text),
    (md5('demo-pregunta-POO-11-C')::uuid::text, 'Devuelve un número entero', FALSE, md5('demo-pregunta-POO-11')::uuid::text),
    (md5('demo-pregunta-POO-11-D')::uuid::text, 'Solo puede existir uno por clase', FALSE, md5('demo-pregunta-POO-11')::uuid::text),
    (md5('demo-pregunta-POO-12-A')::uuid::text, 'Tener varios métodos con el mismo nombre y distintos parámetros', TRUE, md5('demo-pregunta-POO-12')::uuid::text),
    (md5('demo-pregunta-POO-12-B')::uuid::text, 'Redefinir un método heredado', FALSE, md5('demo-pregunta-POO-12')::uuid::text),
    (md5('demo-pregunta-POO-12-C')::uuid::text, 'Ocultar los atributos de la clase', FALSE, md5('demo-pregunta-POO-12')::uuid::text),
    (md5('demo-pregunta-POO-12-D')::uuid::text, 'Crear clases abstractas', FALSE, md5('demo-pregunta-POO-12')::uuid::text),
    (md5('demo-pregunta-POO-13-A')::uuid::text, 'extends', TRUE, md5('demo-pregunta-POO-13')::uuid::text),
    (md5('demo-pregunta-POO-13-B')::uuid::text, 'implements', FALSE, md5('demo-pregunta-POO-13')::uuid::text),
    (md5('demo-pregunta-POO-13-C')::uuid::text, 'inherits', FALSE, md5('demo-pregunta-POO-13')::uuid::text),
    (md5('demo-pregunta-POO-13-D')::uuid::text, 'super', FALSE, md5('demo-pregunta-POO-13')::uuid::text),
    (md5('demo-pregunta-POO-14-A')::uuid::text, 'Interfaces', TRUE, md5('demo-pregunta-POO-14')::uuid::text),
    (md5('demo-pregunta-POO-14-B')::uuid::text, 'Constructores', FALSE, md5('demo-pregunta-POO-14')::uuid::text),
    (md5('demo-pregunta-POO-14-C')::uuid::text, 'Paquetes', FALSE, md5('demo-pregunta-POO-14')::uuid::text),
    (md5('demo-pregunta-POO-14-D')::uuid::text, 'Arreglos', FALSE, md5('demo-pregunta-POO-14')::uuid::text),
    (md5('demo-pregunta-POO-15-A')::uuid::text, 'Acceder a los miembros de la clase base', TRUE, md5('demo-pregunta-POO-15')::uuid::text),
    (md5('demo-pregunta-POO-15-B')::uuid::text, 'Crear un objeto nuevo', FALSE, md5('demo-pregunta-POO-15')::uuid::text),
    (md5('demo-pregunta-POO-15-C')::uuid::text, 'Declarar constantes', FALSE, md5('demo-pregunta-POO-15')::uuid::text),
    (md5('demo-pregunta-POO-15-D')::uuid::text, 'Terminar un ciclo', FALSE, md5('demo-pregunta-POO-15')::uuid::text),
    (md5('demo-pregunta-POO-16-A')::uuid::text, 'El constructor de la clase base', TRUE, md5('demo-pregunta-POO-16')::uuid::text),
    (md5('demo-pregunta-POO-16-B')::uuid::text, 'El constructor de la clase derivada', FALSE, md5('demo-pregunta-POO-16')::uuid::text),
    (md5('demo-pregunta-POO-16-C')::uuid::text, 'El método main', FALSE, md5('demo-pregunta-POO-16')::uuid::text),
    (md5('demo-pregunta-POO-16-D')::uuid::text, 'El recolector de basura', FALSE, md5('demo-pregunta-POO-16')::uuid::text),
    (md5('demo-pregunta-POO-17-A')::uuid::text, 'Redefinir en la clase derivada un método heredado con la misma firma', TRUE, md5('demo-pregunta-POO-17')::uuid::text),
    (md5('demo-pregunta-POO-17-B')::uuid::text, 'Crear métodos con distinto número de parámetros', FALSE, md5('demo-pregunta-POO-17')::uuid::text),
    (md5('demo-pregunta-POO-17-C')::uuid::text, 'Eliminar un método de la clase base', FALSE, md5('demo-pregunta-POO-17')::uuid::text),
    (md5('demo-pregunta-POO-17-D')::uuid::text, 'Cambiar el nombre de la clase', FALSE, md5('demo-pregunta-POO-17')::uuid::text),
    (md5('demo-pregunta-POO-18-A')::uuid::text, 'Sus miembros públicos y protegidos', TRUE, md5('demo-pregunta-POO-18')::uuid::text),
    (md5('demo-pregunta-POO-18-B')::uuid::text, 'Solo sus constructores', FALSE, md5('demo-pregunta-POO-18')::uuid::text),
    (md5('demo-pregunta-POO-18-C')::uuid::text, 'Únicamente sus atributos privados', FALSE, md5('demo-pregunta-POO-18')::uuid::text),
    (md5('demo-pregunta-POO-18-D')::uuid::text, 'Ningún miembro', FALSE, md5('demo-pregunta-POO-18')::uuid::text),
    (md5('demo-pregunta-CONT-1-A')::uuid::text, 'Registra, clasifica y resume las operaciones financieras', TRUE, md5('demo-pregunta-CONT-1')::uuid::text),
    (md5('demo-pregunta-CONT-1-B')::uuid::text, 'Diseña campañas de venta', FALSE, md5('demo-pregunta-CONT-1')::uuid::text),
    (md5('demo-pregunta-CONT-1-C')::uuid::text, 'Programa sistemas de inventario', FALSE, md5('demo-pregunta-CONT-1')::uuid::text),
    (md5('demo-pregunta-CONT-1-D')::uuid::text, 'Calcula exclusivamente impuestos', FALSE, md5('demo-pregunta-CONT-1')::uuid::text),
    (md5('demo-pregunta-CONT-2-A')::uuid::text, 'Apoyar la toma de decisiones económicas', TRUE, md5('demo-pregunta-CONT-2')::uuid::text),
    (md5('demo-pregunta-CONT-2-B')::uuid::text, 'Hacer publicidad de la empresa', FALSE, md5('demo-pregunta-CONT-2')::uuid::text),
    (md5('demo-pregunta-CONT-2-C')::uuid::text, 'Reemplazar la auditoría', FALSE, md5('demo-pregunta-CONT-2')::uuid::text),
    (md5('demo-pregunta-CONT-2-D')::uuid::text, 'Controlar la asistencia del personal', FALSE, md5('demo-pregunta-CONT-2')::uuid::text),
    (md5('demo-pregunta-CONT-3-A')::uuid::text, 'Un acreedor bancario', TRUE, md5('demo-pregunta-CONT-3')::uuid::text),
    (md5('demo-pregunta-CONT-3-B')::uuid::text, 'El gerente de ventas', FALSE, md5('demo-pregunta-CONT-3')::uuid::text),
    (md5('demo-pregunta-CONT-3-C')::uuid::text, 'El jefe de producción', FALSE, md5('demo-pregunta-CONT-3')::uuid::text),
    (md5('demo-pregunta-CONT-3-D')::uuid::text, 'El contador de la empresa', FALSE, md5('demo-pregunta-CONT-3')::uuid::text),
    (md5('demo-pregunta-CONT-4-A')::uuid::text, 'Confiabilidad', TRUE, md5('demo-pregunta-CONT-4')::uuid::text),
    (md5('demo-pregunta-CONT-4-B')::uuid::text, 'Extensión', FALSE, md5('demo-pregunta-CONT-4')::uuid::text),
    (md5('demo-pregunta-CONT-4-C')::uuid::text, 'Antigüedad', FALSE, md5('demo-pregunta-CONT-4')::uuid::text),
    (md5('demo-pregunta-CONT-4-D')::uuid::text, 'Complejidad', FALSE, md5('demo-pregunta-CONT-4')::uuid::text),
    (md5('demo-pregunta-CONT-5-A')::uuid::text, 'Lucrativa, con capital dividido en acciones', TRUE, md5('demo-pregunta-CONT-5')::uuid::text),
    (md5('demo-pregunta-CONT-5-B')::uuid::text, 'Sin fines de lucro', FALSE, md5('demo-pregunta-CONT-5')::uuid::text),
    (md5('demo-pregunta-CONT-5-C')::uuid::text, 'Del gobierno federal', FALSE, md5('demo-pregunta-CONT-5')::uuid::text),
    (md5('demo-pregunta-CONT-5-D')::uuid::text, 'Unipersonal y sin capital', FALSE, md5('demo-pregunta-CONT-5')::uuid::text),
    (md5('demo-pregunta-CONT-6-A')::uuid::text, 'Con fines no lucrativos', TRUE, md5('demo-pregunta-CONT-6')::uuid::text),
    (md5('demo-pregunta-CONT-6-B')::uuid::text, 'Industrial', FALSE, md5('demo-pregunta-CONT-6')::uuid::text),
    (md5('demo-pregunta-CONT-6-C')::uuid::text, 'Comercial lucrativa', FALSE, md5('demo-pregunta-CONT-6')::uuid::text),
    (md5('demo-pregunta-CONT-6-D')::uuid::text, 'Financiera', FALSE, md5('demo-pregunta-CONT-6')::uuid::text),
    (md5('demo-pregunta-CONT-7-A')::uuid::text, 'Activo = Pasivo + Capital', TRUE, md5('demo-pregunta-CONT-7')::uuid::text),
    (md5('demo-pregunta-CONT-7-B')::uuid::text, 'Activo = Pasivo − Capital', FALSE, md5('demo-pregunta-CONT-7')::uuid::text),
    (md5('demo-pregunta-CONT-7-C')::uuid::text, 'Capital = Activo + Pasivo', FALSE, md5('demo-pregunta-CONT-7')::uuid::text),
    (md5('demo-pregunta-CONT-7-D')::uuid::text, 'Pasivo = Activo + Capital', FALSE, md5('demo-pregunta-CONT-7')::uuid::text),
    (md5('demo-pregunta-CONT-8-A')::uuid::text, 'Bancos', TRUE, md5('demo-pregunta-CONT-8')::uuid::text),
    (md5('demo-pregunta-CONT-8-B')::uuid::text, 'Terrenos', FALSE, md5('demo-pregunta-CONT-8')::uuid::text),
    (md5('demo-pregunta-CONT-8-C')::uuid::text, 'Edificios', FALSE, md5('demo-pregunta-CONT-8')::uuid::text),
    (md5('demo-pregunta-CONT-8-D')::uuid::text, 'Patentes', FALSE, md5('demo-pregunta-CONT-8')::uuid::text),
    (md5('demo-pregunta-CONT-9-A')::uuid::text, 'Activo no circulante', TRUE, md5('demo-pregunta-CONT-9')::uuid::text),
    (md5('demo-pregunta-CONT-9-B')::uuid::text, 'Pasivo a corto plazo', FALSE, md5('demo-pregunta-CONT-9')::uuid::text),
    (md5('demo-pregunta-CONT-9-C')::uuid::text, 'Capital contable', FALSE, md5('demo-pregunta-CONT-9')::uuid::text),
    (md5('demo-pregunta-CONT-9-D')::uuid::text, 'Ingreso', FALSE, md5('demo-pregunta-CONT-9')::uuid::text),
    (md5('demo-pregunta-CONT-10-A')::uuid::text, 'Pasivo a corto plazo', TRUE, md5('demo-pregunta-CONT-10')::uuid::text),
    (md5('demo-pregunta-CONT-10-B')::uuid::text, 'Activo circulante', FALSE, md5('demo-pregunta-CONT-10')::uuid::text),
    (md5('demo-pregunta-CONT-10-C')::uuid::text, 'Capital social', FALSE, md5('demo-pregunta-CONT-10')::uuid::text),
    (md5('demo-pregunta-CONT-10-D')::uuid::text, 'Gasto de venta', FALSE, md5('demo-pregunta-CONT-10')::uuid::text),
    (md5('demo-pregunta-CONT-11-A')::uuid::text, 'Los ingresos, costos y gastos de un periodo', TRUE, md5('demo-pregunta-CONT-11')::uuid::text),
    (md5('demo-pregunta-CONT-11-B')::uuid::text, 'Solo los bienes de la empresa', FALSE, md5('demo-pregunta-CONT-11')::uuid::text),
    (md5('demo-pregunta-CONT-11-C')::uuid::text, 'Las aportaciones de los socios', FALSE, md5('demo-pregunta-CONT-11')::uuid::text),
    (md5('demo-pregunta-CONT-11-D')::uuid::text, 'El movimiento del inventario', FALSE, md5('demo-pregunta-CONT-11')::uuid::text),
    (md5('demo-pregunta-CONT-12-A')::uuid::text, '$80,000', TRUE, md5('demo-pregunta-CONT-12')::uuid::text),
    (md5('demo-pregunta-CONT-12-B')::uuid::text, '$200,000', FALSE, md5('demo-pregunta-CONT-12')::uuid::text),
    (md5('demo-pregunta-CONT-12-C')::uuid::text, '$380,000', FALSE, md5('demo-pregunta-CONT-12')::uuid::text),
    (md5('demo-pregunta-CONT-12-D')::uuid::text, '$120,000', FALSE, md5('demo-pregunta-CONT-12')::uuid::text),
    (md5('demo-pregunta-CONT-13-A')::uuid::text, 'Nombre, debe y haber', TRUE, md5('demo-pregunta-CONT-13')::uuid::text),
    (md5('demo-pregunta-CONT-13-B')::uuid::text, 'Fecha, firma y sello', FALSE, md5('demo-pregunta-CONT-13')::uuid::text),
    (md5('demo-pregunta-CONT-13-C')::uuid::text, 'Activo y pasivo', FALSE, md5('demo-pregunta-CONT-13')::uuid::text),
    (md5('demo-pregunta-CONT-13-D')::uuid::text, 'Compras y ventas', FALSE, md5('demo-pregunta-CONT-13')::uuid::text),
    (md5('demo-pregunta-CONT-14-A')::uuid::text, 'Cargo', TRUE, md5('demo-pregunta-CONT-14')::uuid::text),
    (md5('demo-pregunta-CONT-14-B')::uuid::text, 'Abono', FALSE, md5('demo-pregunta-CONT-14')::uuid::text),
    (md5('demo-pregunta-CONT-14-C')::uuid::text, 'Saldo acreedor', FALSE, md5('demo-pregunta-CONT-14')::uuid::text),
    (md5('demo-pregunta-CONT-14-D')::uuid::text, 'Ajuste negativo', FALSE, md5('demo-pregunta-CONT-14')::uuid::text),
    (md5('demo-pregunta-CONT-15-A')::uuid::text, 'Abono', TRUE, md5('demo-pregunta-CONT-15')::uuid::text),
    (md5('demo-pregunta-CONT-15-B')::uuid::text, 'Cargo', FALSE, md5('demo-pregunta-CONT-15')::uuid::text),
    (md5('demo-pregunta-CONT-15-C')::uuid::text, 'Saldo deudor', FALSE, md5('demo-pregunta-CONT-15')::uuid::text),
    (md5('demo-pregunta-CONT-15-D')::uuid::text, 'Traspaso', FALSE, md5('demo-pregunta-CONT-15')::uuid::text),
    (md5('demo-pregunta-CONT-16-A')::uuid::text, 'La suma de los cargos es igual a la suma de los abonos', TRUE, md5('demo-pregunta-CONT-16')::uuid::text),
    (md5('demo-pregunta-CONT-16-B')::uuid::text, 'Solo se registran cargos', FALSE, md5('demo-pregunta-CONT-16')::uuid::text),
    (md5('demo-pregunta-CONT-16-C')::uuid::text, 'Los abonos siempre superan a los cargos', FALSE, md5('demo-pregunta-CONT-16')::uuid::text),
    (md5('demo-pregunta-CONT-16-D')::uuid::text, 'Se afecta una sola cuenta', FALSE, md5('demo-pregunta-CONT-16')::uuid::text),
    (md5('demo-pregunta-CONT-17-A')::uuid::text, 'Deudor', TRUE, md5('demo-pregunta-CONT-17')::uuid::text),
    (md5('demo-pregunta-CONT-17-B')::uuid::text, 'Acreedor', FALSE, md5('demo-pregunta-CONT-17')::uuid::text),
    (md5('demo-pregunta-CONT-17-C')::uuid::text, 'Saldado', FALSE, md5('demo-pregunta-CONT-17')::uuid::text),
    (md5('demo-pregunta-CONT-17-D')::uuid::text, 'Negativo', FALSE, md5('demo-pregunta-CONT-17')::uuid::text),
    (md5('demo-pregunta-CONT-18-A')::uuid::text, 'Se carga Proveedores y se abona Caja', TRUE, md5('demo-pregunta-CONT-18')::uuid::text),
    (md5('demo-pregunta-CONT-18-B')::uuid::text, 'Se carga Caja y se abona Proveedores', FALSE, md5('demo-pregunta-CONT-18')::uuid::text),
    (md5('demo-pregunta-CONT-18-C')::uuid::text, 'Se cargan ambas cuentas', FALSE, md5('demo-pregunta-CONT-18')::uuid::text),
    (md5('demo-pregunta-CONT-18-D')::uuid::text, 'Se abonan ambas cuentas', FALSE, md5('demo-pregunta-CONT-18')::uuid::text),
    (md5('demo-pregunta-QUIM-1-A')::uuid::text, 'Electrón', TRUE, md5('demo-pregunta-QUIM-1')::uuid::text),
    (md5('demo-pregunta-QUIM-1-B')::uuid::text, 'Protón', FALSE, md5('demo-pregunta-QUIM-1')::uuid::text),
    (md5('demo-pregunta-QUIM-1-C')::uuid::text, 'Neutrón', FALSE, md5('demo-pregunta-QUIM-1')::uuid::text),
    (md5('demo-pregunta-QUIM-1-D')::uuid::text, 'Núcleo', FALSE, md5('demo-pregunta-QUIM-1')::uuid::text),
    (md5('demo-pregunta-QUIM-2-A')::uuid::text, 'La cantidad de protones en el núcleo', TRUE, md5('demo-pregunta-QUIM-2')::uuid::text),
    (md5('demo-pregunta-QUIM-2-B')::uuid::text, 'La suma de protones y neutrones', FALSE, md5('demo-pregunta-QUIM-2')::uuid::text),
    (md5('demo-pregunta-QUIM-2-C')::uuid::text, 'El número de neutrones', FALSE, md5('demo-pregunta-QUIM-2')::uuid::text),
    (md5('demo-pregunta-QUIM-2-D')::uuid::text, 'La masa del átomo', FALSE, md5('demo-pregunta-QUIM-2')::uuid::text),
    (md5('demo-pregunta-QUIM-3-A')::uuid::text, 'Pasa de una órbita de mayor energía a una de menor energía', TRUE, md5('demo-pregunta-QUIM-3')::uuid::text),
    (md5('demo-pregunta-QUIM-3-B')::uuid::text, 'Permanece en la misma órbita', FALSE, md5('demo-pregunta-QUIM-3')::uuid::text),
    (md5('demo-pregunta-QUIM-3-C')::uuid::text, 'Se une al núcleo', FALSE, md5('demo-pregunta-QUIM-3')::uuid::text),
    (md5('demo-pregunta-QUIM-3-D')::uuid::text, 'Aumenta su masa', FALSE, md5('demo-pregunta-QUIM-3')::uuid::text),
    (md5('demo-pregunta-QUIM-4-A')::uuid::text, 'El nivel de energía del electrón', TRUE, md5('demo-pregunta-QUIM-4')::uuid::text),
    (md5('demo-pregunta-QUIM-4-B')::uuid::text, 'El giro del electrón', FALSE, md5('demo-pregunta-QUIM-4')::uuid::text),
    (md5('demo-pregunta-QUIM-4-C')::uuid::text, 'La orientación del orbital', FALSE, md5('demo-pregunta-QUIM-4')::uuid::text),
    (md5('demo-pregunta-QUIM-4-D')::uuid::text, 'La carga del núcleo', FALSE, md5('demo-pregunta-QUIM-4')::uuid::text),
    (md5('demo-pregunta-QUIM-5-A')::uuid::text, 'Dos electrones de un átomo no pueden tener sus cuatro números cuánticos iguales', TRUE, md5('demo-pregunta-QUIM-5')::uuid::text),
    (md5('demo-pregunta-QUIM-5-B')::uuid::text, 'Los electrones ocupan primero los orbitales de mayor energía', FALSE, md5('demo-pregunta-QUIM-5')::uuid::text),
    (md5('demo-pregunta-QUIM-5-C')::uuid::text, 'Los electrones se aparean antes de ocupar orbitales vacíos', FALSE, md5('demo-pregunta-QUIM-5')::uuid::text),
    (md5('demo-pregunta-QUIM-5-D')::uuid::text, 'La posición y la velocidad se conocen con exactitud', FALSE, md5('demo-pregunta-QUIM-5')::uuid::text),
    (md5('demo-pregunta-QUIM-6-A')::uuid::text, '1s² 2s² 2p⁴', TRUE, md5('demo-pregunta-QUIM-6')::uuid::text),
    (md5('demo-pregunta-QUIM-6-B')::uuid::text, '1s² 2s² 2p⁶', FALSE, md5('demo-pregunta-QUIM-6')::uuid::text),
    (md5('demo-pregunta-QUIM-6-C')::uuid::text, '1s² 2s⁴ 2p²', FALSE, md5('demo-pregunta-QUIM-6')::uuid::text),
    (md5('demo-pregunta-QUIM-6-D')::uuid::text, '1s² 2p⁶', FALSE, md5('demo-pregunta-QUIM-6')::uuid::text),
    (md5('demo-pregunta-QUIM-7-A')::uuid::text, 'Periodos', TRUE, md5('demo-pregunta-QUIM-7')::uuid::text),
    (md5('demo-pregunta-QUIM-7-B')::uuid::text, 'Grupos', FALSE, md5('demo-pregunta-QUIM-7')::uuid::text),
    (md5('demo-pregunta-QUIM-7-C')::uuid::text, 'Familias', FALSE, md5('demo-pregunta-QUIM-7')::uuid::text),
    (md5('demo-pregunta-QUIM-7-D')::uuid::text, 'Bloques', FALSE, md5('demo-pregunta-QUIM-7')::uuid::text),
    (md5('demo-pregunta-QUIM-8-A')::uuid::text, 'Gases nobles', TRUE, md5('demo-pregunta-QUIM-8')::uuid::text),
    (md5('demo-pregunta-QUIM-8-B')::uuid::text, 'Halógenos', FALSE, md5('demo-pregunta-QUIM-8')::uuid::text),
    (md5('demo-pregunta-QUIM-8-C')::uuid::text, 'Metales alcalinos', FALSE, md5('demo-pregunta-QUIM-8')::uuid::text),
    (md5('demo-pregunta-QUIM-8-D')::uuid::text, 'Metales de transición', FALSE, md5('demo-pregunta-QUIM-8')::uuid::text),
    (md5('demo-pregunta-QUIM-9-A')::uuid::text, 'Disminuye de izquierda a derecha', TRUE, md5('demo-pregunta-QUIM-9')::uuid::text),
    (md5('demo-pregunta-QUIM-9-B')::uuid::text, 'Aumenta de izquierda a derecha', FALSE, md5('demo-pregunta-QUIM-9')::uuid::text),
    (md5('demo-pregunta-QUIM-9-C')::uuid::text, 'Permanece constante', FALSE, md5('demo-pregunta-QUIM-9')::uuid::text),
    (md5('demo-pregunta-QUIM-9-D')::uuid::text, 'Depende solo de los neutrones', FALSE, md5('demo-pregunta-QUIM-9')::uuid::text),
    (md5('demo-pregunta-QUIM-10-A')::uuid::text, 'Quitar un electrón a un átomo en estado gaseoso', TRUE, md5('demo-pregunta-QUIM-10')::uuid::text),
    (md5('demo-pregunta-QUIM-10-B')::uuid::text, 'Agregar un protón al núcleo', FALSE, md5('demo-pregunta-QUIM-10')::uuid::text),
    (md5('demo-pregunta-QUIM-10-C')::uuid::text, 'Romper un enlace iónico', FALSE, md5('demo-pregunta-QUIM-10')::uuid::text),
    (md5('demo-pregunta-QUIM-10-D')::uuid::text, 'Fundir un metal', FALSE, md5('demo-pregunta-QUIM-10')::uuid::text),
    (md5('demo-pregunta-QUIM-11-A')::uuid::text, 'Flúor', TRUE, md5('demo-pregunta-QUIM-11')::uuid::text),
    (md5('demo-pregunta-QUIM-11-B')::uuid::text, 'Sodio', FALSE, md5('demo-pregunta-QUIM-11')::uuid::text),
    (md5('demo-pregunta-QUIM-11-C')::uuid::text, 'Hierro', FALSE, md5('demo-pregunta-QUIM-11')::uuid::text),
    (md5('demo-pregunta-QUIM-11-D')::uuid::text, 'Helio', FALSE, md5('demo-pregunta-QUIM-11')::uuid::text),
    (md5('demo-pregunta-QUIM-12-A')::uuid::text, 'Mercurio', TRUE, md5('demo-pregunta-QUIM-12')::uuid::text),
    (md5('demo-pregunta-QUIM-12-B')::uuid::text, 'Oxígeno', FALSE, md5('demo-pregunta-QUIM-12')::uuid::text),
    (md5('demo-pregunta-QUIM-12-C')::uuid::text, 'Nitrógeno', FALSE, md5('demo-pregunta-QUIM-12')::uuid::text),
    (md5('demo-pregunta-QUIM-12-D')::uuid::text, 'Helio', FALSE, md5('demo-pregunta-QUIM-12')::uuid::text),
    (md5('demo-pregunta-QUIM-13-A')::uuid::text, 'Completar ocho electrones en su capa de valencia', TRUE, md5('demo-pregunta-QUIM-13')::uuid::text),
    (md5('demo-pregunta-QUIM-13-B')::uuid::text, 'Tener ocho protones', FALSE, md5('demo-pregunta-QUIM-13')::uuid::text),
    (md5('demo-pregunta-QUIM-13-C')::uuid::text, 'Formar ocho enlaces', FALSE, md5('demo-pregunta-QUIM-13')::uuid::text),
    (md5('demo-pregunta-QUIM-13-D')::uuid::text, 'Perder todos sus electrones', FALSE, md5('demo-pregunta-QUIM-13')::uuid::text),
    (md5('demo-pregunta-QUIM-14-A')::uuid::text, 'Comparten electrones', TRUE, md5('demo-pregunta-QUIM-14')::uuid::text),
    (md5('demo-pregunta-QUIM-14-B')::uuid::text, 'Transfieren electrones', FALSE, md5('demo-pregunta-QUIM-14')::uuid::text),
    (md5('demo-pregunta-QUIM-14-C')::uuid::text, 'Comparten protones', FALSE, md5('demo-pregunta-QUIM-14')::uuid::text),
    (md5('demo-pregunta-QUIM-14-D')::uuid::text, 'Pierden neutrones', FALSE, md5('demo-pregunta-QUIM-14')::uuid::text),
    (md5('demo-pregunta-QUIM-15-A')::uuid::text, 'Covalente no polar', TRUE, md5('demo-pregunta-QUIM-15')::uuid::text),
    (md5('demo-pregunta-QUIM-15-B')::uuid::text, 'Iónico', FALSE, md5('demo-pregunta-QUIM-15')::uuid::text),
    (md5('demo-pregunta-QUIM-15-C')::uuid::text, 'Covalente polar', FALSE, md5('demo-pregunta-QUIM-15')::uuid::text),
    (md5('demo-pregunta-QUIM-15-D')::uuid::text, 'Metálico', FALSE, md5('demo-pregunta-QUIM-15')::uuid::text),
    (md5('demo-pregunta-QUIM-16-A')::uuid::text, 'Un metal y un no metal con gran diferencia de electronegatividad', TRUE, md5('demo-pregunta-QUIM-16')::uuid::text),
    (md5('demo-pregunta-QUIM-16-B')::uuid::text, 'Dos no metales iguales', FALSE, md5('demo-pregunta-QUIM-16')::uuid::text),
    (md5('demo-pregunta-QUIM-16-C')::uuid::text, 'Dos gases nobles', FALSE, md5('demo-pregunta-QUIM-16')::uuid::text),
    (md5('demo-pregunta-QUIM-16-D')::uuid::text, 'Dos metales alcalinos', FALSE, md5('demo-pregunta-QUIM-16')::uuid::text),
    (md5('demo-pregunta-QUIM-17-A')::uuid::text, 'Cloruro de sodio (NaCl)', TRUE, md5('demo-pregunta-QUIM-17')::uuid::text),
    (md5('demo-pregunta-QUIM-17-B')::uuid::text, 'Metano (CH₄)', FALSE, md5('demo-pregunta-QUIM-17')::uuid::text),
    (md5('demo-pregunta-QUIM-17-C')::uuid::text, 'Agua (H₂O)', FALSE, md5('demo-pregunta-QUIM-17')::uuid::text),
    (md5('demo-pregunta-QUIM-17-D')::uuid::text, 'Oxígeno (O₂)', FALSE, md5('demo-pregunta-QUIM-17')::uuid::text),
    (md5('demo-pregunta-QUIM-18-A')::uuid::text, 'Covalente polar', TRUE, md5('demo-pregunta-QUIM-18')::uuid::text),
    (md5('demo-pregunta-QUIM-18-B')::uuid::text, 'Iónico', FALSE, md5('demo-pregunta-QUIM-18')::uuid::text),
    (md5('demo-pregunta-QUIM-18-C')::uuid::text, 'Metálico', FALSE, md5('demo-pregunta-QUIM-18')::uuid::text),
    (md5('demo-pregunta-QUIM-18-D')::uuid::text, 'Covalente no polar', FALSE, md5('demo-pregunta-QUIM-18')::uuid::text),
    (md5('demo-pregunta-ALGL-1-A')::uuid::text, '−1', TRUE, md5('demo-pregunta-ALGL-1')::uuid::text),
    (md5('demo-pregunta-ALGL-1-B')::uuid::text, '1', FALSE, md5('demo-pregunta-ALGL-1')::uuid::text),
    (md5('demo-pregunta-ALGL-1-C')::uuid::text, 'i', FALSE, md5('demo-pregunta-ALGL-1')::uuid::text),
    (md5('demo-pregunta-ALGL-1-D')::uuid::text, '0', FALSE, md5('demo-pregunta-ALGL-1')::uuid::text),
    (md5('demo-pregunta-ALGL-2-A')::uuid::text, '3 + 2i', TRUE, md5('demo-pregunta-ALGL-2')::uuid::text),
    (md5('demo-pregunta-ALGL-2-B')::uuid::text, '1 + 4i', FALSE, md5('demo-pregunta-ALGL-2')::uuid::text),
    (md5('demo-pregunta-ALGL-2-C')::uuid::text, '3 + 4i', FALSE, md5('demo-pregunta-ALGL-2')::uuid::text),
    (md5('demo-pregunta-ALGL-2-D')::uuid::text, '2 − 3i', FALSE, md5('demo-pregunta-ALGL-2')::uuid::text),
    (md5('demo-pregunta-ALGL-3-A')::uuid::text, '4 + 5i', TRUE, md5('demo-pregunta-ALGL-3')::uuid::text),
    (md5('demo-pregunta-ALGL-3-B')::uuid::text, '−4 + 5i', FALSE, md5('demo-pregunta-ALGL-3')::uuid::text),
    (md5('demo-pregunta-ALGL-3-C')::uuid::text, '−4 − 5i', FALSE, md5('demo-pregunta-ALGL-3')::uuid::text),
    (md5('demo-pregunta-ALGL-3-D')::uuid::text, '5 − 4i', FALSE, md5('demo-pregunta-ALGL-3')::uuid::text),
    (md5('demo-pregunta-ALGL-4-A')::uuid::text, '5', TRUE, md5('demo-pregunta-ALGL-4')::uuid::text),
    (md5('demo-pregunta-ALGL-4-B')::uuid::text, '7', FALSE, md5('demo-pregunta-ALGL-4')::uuid::text),
    (md5('demo-pregunta-ALGL-4-C')::uuid::text, '25', FALSE, md5('demo-pregunta-ALGL-4')::uuid::text),
    (md5('demo-pregunta-ALGL-4-D')::uuid::text, '1', FALSE, md5('demo-pregunta-ALGL-4')::uuid::text),
    (md5('demo-pregunta-ALGL-5-A')::uuid::text, 'Su módulo y su argumento', TRUE, md5('demo-pregunta-ALGL-5')::uuid::text),
    (md5('demo-pregunta-ALGL-5-B')::uuid::text, 'Solo su parte real', FALSE, md5('demo-pregunta-ALGL-5')::uuid::text),
    (md5('demo-pregunta-ALGL-5-C')::uuid::text, 'Su conjugado', FALSE, md5('demo-pregunta-ALGL-5')::uuid::text),
    (md5('demo-pregunta-ALGL-5-D')::uuid::text, 'Su inverso aditivo', FALSE, md5('demo-pregunta-ALGL-5')::uuid::text),
    (md5('demo-pregunta-ALGL-6-A')::uuid::text, 'Calcular potencias y raíces de números complejos', TRUE, md5('demo-pregunta-ALGL-6')::uuid::text),
    (md5('demo-pregunta-ALGL-6-B')::uuid::text, 'Sumar matrices', FALSE, md5('demo-pregunta-ALGL-6')::uuid::text),
    (md5('demo-pregunta-ALGL-6-C')::uuid::text, 'Resolver sistemas lineales', FALSE, md5('demo-pregunta-ALGL-6')::uuid::text),
    (md5('demo-pregunta-ALGL-6-D')::uuid::text, 'Calcular determinantes', FALSE, md5('demo-pregunta-ALGL-6')::uuid::text),
    (md5('demo-pregunta-ALGL-7-A')::uuid::text, 'n filas', TRUE, md5('demo-pregunta-ALGL-7')::uuid::text),
    (md5('demo-pregunta-ALGL-7-B')::uuid::text, 'm filas', FALSE, md5('demo-pregunta-ALGL-7')::uuid::text),
    (md5('demo-pregunta-ALGL-7-C')::uuid::text, 'n columnas', FALSE, md5('demo-pregunta-ALGL-7')::uuid::text),
    (md5('demo-pregunta-ALGL-7-D')::uuid::text, 'm columnas', FALSE, md5('demo-pregunta-ALGL-7')::uuid::text),
    (md5('demo-pregunta-ALGL-8-A')::uuid::text, 'Unos en la diagonal principal y ceros fuera de ella', TRUE, md5('demo-pregunta-ALGL-8')::uuid::text),
    (md5('demo-pregunta-ALGL-8-B')::uuid::text, 'Todos sus elementos iguales a uno', FALSE, md5('demo-pregunta-ALGL-8')::uuid::text),
    (md5('demo-pregunta-ALGL-8-C')::uuid::text, 'Ceros en la diagonal principal', FALSE, md5('demo-pregunta-ALGL-8')::uuid::text),
    (md5('demo-pregunta-ALGL-8-D')::uuid::text, 'Una sola fila', FALSE, md5('demo-pregunta-ALGL-8')::uuid::text),
    (md5('demo-pregunta-ALGL-9-A')::uuid::text, 'Distinto de cero', TRUE, md5('demo-pregunta-ALGL-9')::uuid::text),
    (md5('demo-pregunta-ALGL-9-B')::uuid::text, 'Igual a cero', FALSE, md5('demo-pregunta-ALGL-9')::uuid::text),
    (md5('demo-pregunta-ALGL-9-C')::uuid::text, 'Negativo', FALSE, md5('demo-pregunta-ALGL-9')::uuid::text),
    (md5('demo-pregunta-ALGL-9-D')::uuid::text, 'Igual a uno', FALSE, md5('demo-pregunta-ALGL-9')::uuid::text),
    (md5('demo-pregunta-ALGL-10-A')::uuid::text, '2', TRUE, md5('demo-pregunta-ALGL-10')::uuid::text),
    (md5('demo-pregunta-ALGL-10-B')::uuid::text, '10', FALSE, md5('demo-pregunta-ALGL-10')::uuid::text),
    (md5('demo-pregunta-ALGL-10-C')::uuid::text, '−2', FALSE, md5('demo-pregunta-ALGL-10')::uuid::text),
    (md5('demo-pregunta-ALGL-10-D')::uuid::text, '6', FALSE, md5('demo-pregunta-ALGL-10')::uuid::text),
    (md5('demo-pregunta-ALGL-11-A')::uuid::text, 'Cambia de signo', TRUE, md5('demo-pregunta-ALGL-11')::uuid::text),
    (md5('demo-pregunta-ALGL-11-B')::uuid::text, 'Se duplica', FALSE, md5('demo-pregunta-ALGL-11')::uuid::text),
    (md5('demo-pregunta-ALGL-11-C')::uuid::text, 'No cambia', FALSE, md5('demo-pregunta-ALGL-11')::uuid::text),
    (md5('demo-pregunta-ALGL-11-D')::uuid::text, 'Se vuelve cero', FALSE, md5('demo-pregunta-ALGL-11')::uuid::text),
    (md5('demo-pregunta-ALGL-12-A')::uuid::text, '0', TRUE, md5('demo-pregunta-ALGL-12')::uuid::text),
    (md5('demo-pregunta-ALGL-12-B')::uuid::text, '1', FALSE, md5('demo-pregunta-ALGL-12')::uuid::text),
    (md5('demo-pregunta-ALGL-12-C')::uuid::text, '−1', FALSE, md5('demo-pregunta-ALGL-12')::uuid::text),
    (md5('demo-pregunta-ALGL-12-D')::uuid::text, 'Indefinido', FALSE, md5('demo-pregunta-ALGL-12')::uuid::text),
    (md5('demo-pregunta-ALGL-13-A')::uuid::text, 'Compatible indeterminado', TRUE, md5('demo-pregunta-ALGL-13')::uuid::text),
    (md5('demo-pregunta-ALGL-13-B')::uuid::text, 'Compatible determinado', FALSE, md5('demo-pregunta-ALGL-13')::uuid::text),
    (md5('demo-pregunta-ALGL-13-C')::uuid::text, 'Incompatible', FALSE, md5('demo-pregunta-ALGL-13')::uuid::text),
    (md5('demo-pregunta-ALGL-13-D')::uuid::text, 'Homogéneo trivial', FALSE, md5('demo-pregunta-ALGL-13')::uuid::text),
    (md5('demo-pregunta-ALGL-14-A')::uuid::text, 'Sin solución', TRUE, md5('demo-pregunta-ALGL-14')::uuid::text),
    (md5('demo-pregunta-ALGL-14-B')::uuid::text, 'Con solución única', FALSE, md5('demo-pregunta-ALGL-14')::uuid::text),
    (md5('demo-pregunta-ALGL-14-C')::uuid::text, 'Con infinitas soluciones', FALSE, md5('demo-pregunta-ALGL-14')::uuid::text),
    (md5('demo-pregunta-ALGL-14-D')::uuid::text, 'Homogéneo', FALSE, md5('demo-pregunta-ALGL-14')::uuid::text),
    (md5('demo-pregunta-ALGL-15-A')::uuid::text, 'Escalonada reducida', TRUE, md5('demo-pregunta-ALGL-15')::uuid::text),
    (md5('demo-pregunta-ALGL-15-B')::uuid::text, 'Triangular inferior', FALSE, md5('demo-pregunta-ALGL-15')::uuid::text),
    (md5('demo-pregunta-ALGL-15-C')::uuid::text, 'Diagonal de ceros', FALSE, md5('demo-pregunta-ALGL-15')::uuid::text),
    (md5('demo-pregunta-ALGL-15-D')::uuid::text, 'Transpuesta', FALSE, md5('demo-pregunta-ALGL-15')::uuid::text),
    (md5('demo-pregunta-ALGL-16-A')::uuid::text, 'x = 3, y = 2', TRUE, md5('demo-pregunta-ALGL-16')::uuid::text),
    (md5('demo-pregunta-ALGL-16-B')::uuid::text, 'x = 2, y = 3', FALSE, md5('demo-pregunta-ALGL-16')::uuid::text),
    (md5('demo-pregunta-ALGL-16-C')::uuid::text, 'x = 4, y = 1', FALSE, md5('demo-pregunta-ALGL-16')::uuid::text),
    (md5('demo-pregunta-ALGL-16-D')::uuid::text, 'x = 5, y = 0', FALSE, md5('demo-pregunta-ALGL-16')::uuid::text),
    (md5('demo-pregunta-ALGL-17-A')::uuid::text, 'Es cuadrada y su determinante es distinto de cero', TRUE, md5('demo-pregunta-ALGL-17')::uuid::text),
    (md5('demo-pregunta-ALGL-17-B')::uuid::text, 'Tiene más filas que columnas', FALSE, md5('demo-pregunta-ALGL-17')::uuid::text),
    (md5('demo-pregunta-ALGL-17-C')::uuid::text, 'Es la matriz nula', FALSE, md5('demo-pregunta-ALGL-17')::uuid::text),
    (md5('demo-pregunta-ALGL-17-D')::uuid::text, 'Tiene determinante igual a cero', FALSE, md5('demo-pregunta-ALGL-17')::uuid::text),
    (md5('demo-pregunta-ALGL-18-A')::uuid::text, 'Reemplazar la columna de x por los términos independientes', TRUE, md5('demo-pregunta-ALGL-18')::uuid::text),
    (md5('demo-pregunta-ALGL-18-B')::uuid::text, 'Eliminar la primera fila', FALSE, md5('demo-pregunta-ALGL-18')::uuid::text),
    (md5('demo-pregunta-ALGL-18-C')::uuid::text, 'Transponer la matriz de coeficientes', FALSE, md5('demo-pregunta-ALGL-18')::uuid::text),
    (md5('demo-pregunta-ALGL-18-D')::uuid::text, 'Multiplicar la matriz por x', FALSE, md5('demo-pregunta-ALGL-18')::uuid::text),
    (md5('demo-pregunta-PEST-1-A')::uuid::text, 'Un subconjunto representativo de la población', TRUE, md5('demo-pregunta-PEST-1')::uuid::text),
    (md5('demo-pregunta-PEST-1-B')::uuid::text, 'El total de elementos en estudio', FALSE, md5('demo-pregunta-PEST-1')::uuid::text),
    (md5('demo-pregunta-PEST-1-C')::uuid::text, 'Un parámetro de la población', FALSE, md5('demo-pregunta-PEST-1')::uuid::text),
    (md5('demo-pregunta-PEST-1-D')::uuid::text, 'Un tipo de gráfica', FALSE, md5('demo-pregunta-PEST-1')::uuid::text),
    (md5('demo-pregunta-PEST-2-A')::uuid::text, '7', TRUE, md5('demo-pregunta-PEST-2')::uuid::text),
    (md5('demo-pregunta-PEST-2-B')::uuid::text, '6', FALSE, md5('demo-pregunta-PEST-2')::uuid::text),
    (md5('demo-pregunta-PEST-2-C')::uuid::text, '8', FALSE, md5('demo-pregunta-PEST-2')::uuid::text),
    (md5('demo-pregunta-PEST-2-D')::uuid::text, '28', FALSE, md5('demo-pregunta-PEST-2')::uuid::text),
    (md5('demo-pregunta-PEST-3-A')::uuid::text, '9', TRUE, md5('demo-pregunta-PEST-3')::uuid::text),
    (md5('demo-pregunta-PEST-3-B')::uuid::text, '7', FALSE, md5('demo-pregunta-PEST-3')::uuid::text),
    (md5('demo-pregunta-PEST-3-C')::uuid::text, '12', FALSE, md5('demo-pregunta-PEST-3')::uuid::text),
    (md5('demo-pregunta-PEST-3-D')::uuid::text, '9.2', FALSE, md5('demo-pregunta-PEST-3')::uuid::text),
    (md5('demo-pregunta-PEST-4-A')::uuid::text, '3', TRUE, md5('demo-pregunta-PEST-4')::uuid::text),
    (md5('demo-pregunta-PEST-4-B')::uuid::text, '5', FALSE, md5('demo-pregunta-PEST-4')::uuid::text),
    (md5('demo-pregunta-PEST-4-C')::uuid::text, '2', FALSE, md5('demo-pregunta-PEST-4')::uuid::text),
    (md5('demo-pregunta-PEST-4-D')::uuid::text, '7', FALSE, md5('demo-pregunta-PEST-4')::uuid::text),
    (md5('demo-pregunta-PEST-5-A')::uuid::text, 'La raíz cuadrada de la varianza', TRUE, md5('demo-pregunta-PEST-5')::uuid::text),
    (md5('demo-pregunta-PEST-5-B')::uuid::text, 'El cuadrado de la media', FALSE, md5('demo-pregunta-PEST-5')::uuid::text),
    (md5('demo-pregunta-PEST-5-C')::uuid::text, 'La diferencia entre el valor máximo y el mínimo', FALSE, md5('demo-pregunta-PEST-5')::uuid::text),
    (md5('demo-pregunta-PEST-5-D')::uuid::text, 'El valor que más se repite', FALSE, md5('demo-pregunta-PEST-5')::uuid::text),
    (md5('demo-pregunta-PEST-6-A')::uuid::text, 'La distribución de frecuencias de datos agrupados', TRUE, md5('demo-pregunta-PEST-6')::uuid::text),
    (md5('demo-pregunta-PEST-6-B')::uuid::text, 'La relación entre dos variables', FALSE, md5('demo-pregunta-PEST-6')::uuid::text),
    (md5('demo-pregunta-PEST-6-C')::uuid::text, 'Una serie de tiempo', FALSE, md5('demo-pregunta-PEST-6')::uuid::text),
    (md5('demo-pregunta-PEST-6-D')::uuid::text, 'Las proporciones de un total en un círculo', FALSE, md5('demo-pregunta-PEST-6')::uuid::text),
    (md5('demo-pregunta-PEST-7-A')::uuid::text, '24', TRUE, md5('demo-pregunta-PEST-7')::uuid::text),
    (md5('demo-pregunta-PEST-7-B')::uuid::text, '16', FALSE, md5('demo-pregunta-PEST-7')::uuid::text),
    (md5('demo-pregunta-PEST-7-C')::uuid::text, '12', FALSE, md5('demo-pregunta-PEST-7')::uuid::text),
    (md5('demo-pregunta-PEST-7-D')::uuid::text, '4', FALSE, md5('demo-pregunta-PEST-7')::uuid::text),
    (md5('demo-pregunta-PEST-8-A')::uuid::text, '10', TRUE, md5('demo-pregunta-PEST-8')::uuid::text),
    (md5('demo-pregunta-PEST-8-B')::uuid::text, '20', FALSE, md5('demo-pregunta-PEST-8')::uuid::text),
    (md5('demo-pregunta-PEST-8-C')::uuid::text, '25', FALSE, md5('demo-pregunta-PEST-8')::uuid::text),
    (md5('demo-pregunta-PEST-8-D')::uuid::text, '5', FALSE, md5('demo-pregunta-PEST-8')::uuid::text),
    (md5('demo-pregunta-PEST-9-A')::uuid::text, '4', TRUE, md5('demo-pregunta-PEST-9')::uuid::text),
    (md5('demo-pregunta-PEST-9-B')::uuid::text, '2', FALSE, md5('demo-pregunta-PEST-9')::uuid::text),
    (md5('demo-pregunta-PEST-9-C')::uuid::text, '3', FALSE, md5('demo-pregunta-PEST-9')::uuid::text),
    (md5('demo-pregunta-PEST-9-D')::uuid::text, '6', FALSE, md5('demo-pregunta-PEST-9')::uuid::text),
    (md5('demo-pregunta-PEST-10-A')::uuid::text, '1/2', TRUE, md5('demo-pregunta-PEST-10')::uuid::text),
    (md5('demo-pregunta-PEST-10-B')::uuid::text, '1/3', FALSE, md5('demo-pregunta-PEST-10')::uuid::text),
    (md5('demo-pregunta-PEST-10-C')::uuid::text, '1/6', FALSE, md5('demo-pregunta-PEST-10')::uuid::text),
    (md5('demo-pregunta-PEST-10-D')::uuid::text, '2/3', FALSE, md5('demo-pregunta-PEST-10')::uuid::text),
    (md5('demo-pregunta-PEST-11-A')::uuid::text, 'P(A ∩ B) / P(B)', TRUE, md5('demo-pregunta-PEST-11')::uuid::text),
    (md5('demo-pregunta-PEST-11-B')::uuid::text, 'P(A) · P(B)', FALSE, md5('demo-pregunta-PEST-11')::uuid::text),
    (md5('demo-pregunta-PEST-11-C')::uuid::text, 'P(A) + P(B)', FALSE, md5('demo-pregunta-PEST-11')::uuid::text),
    (md5('demo-pregunta-PEST-11-D')::uuid::text, 'P(B) / P(A)', FALSE, md5('demo-pregunta-PEST-11')::uuid::text),
    (md5('demo-pregunta-PEST-12-A')::uuid::text, 'Actualizar una probabilidad a partir de nueva evidencia', TRUE, md5('demo-pregunta-PEST-12')::uuid::text),
    (md5('demo-pregunta-PEST-12-B')::uuid::text, 'Contar permutaciones', FALSE, md5('demo-pregunta-PEST-12')::uuid::text),
    (md5('demo-pregunta-PEST-12-C')::uuid::text, 'Calcular la media de una muestra', FALSE, md5('demo-pregunta-PEST-12')::uuid::text),
    (md5('demo-pregunta-PEST-12-D')::uuid::text, 'Graficar frecuencias', FALSE, md5('demo-pregunta-PEST-12')::uuid::text),
    (md5('demo-pregunta-PEST-13-A')::uuid::text, 'La suma de cada valor multiplicado por su probabilidad', TRUE, md5('demo-pregunta-PEST-13')::uuid::text),
    (md5('demo-pregunta-PEST-13-B')::uuid::text, 'El valor más frecuente', FALSE, md5('demo-pregunta-PEST-13')::uuid::text),
    (md5('demo-pregunta-PEST-13-C')::uuid::text, 'El valor máximo posible', FALSE, md5('demo-pregunta-PEST-13')::uuid::text),
    (md5('demo-pregunta-PEST-13-D')::uuid::text, 'La diferencia entre sus valores', FALSE, md5('demo-pregunta-PEST-13')::uuid::text),
    (md5('demo-pregunta-PEST-14-A')::uuid::text, '3.5', TRUE, md5('demo-pregunta-PEST-14')::uuid::text),
    (md5('demo-pregunta-PEST-14-B')::uuid::text, '3', FALSE, md5('demo-pregunta-PEST-14')::uuid::text),
    (md5('demo-pregunta-PEST-14-C')::uuid::text, '6', FALSE, md5('demo-pregunta-PEST-14')::uuid::text),
    (md5('demo-pregunta-PEST-14-D')::uuid::text, '4', FALSE, md5('demo-pregunta-PEST-14')::uuid::text),
    (md5('demo-pregunta-PEST-15-A')::uuid::text, 'La dispersión de sus valores respecto al valor esperado', TRUE, md5('demo-pregunta-PEST-15')::uuid::text),
    (md5('demo-pregunta-PEST-15-B')::uuid::text, 'Su valor central', FALSE, md5('demo-pregunta-PEST-15')::uuid::text),
    (md5('demo-pregunta-PEST-15-C')::uuid::text, 'Su probabilidad máxima', FALSE, md5('demo-pregunta-PEST-15')::uuid::text),
    (md5('demo-pregunta-PEST-15-D')::uuid::text, 'El número de resultados posibles', FALSE, md5('demo-pregunta-PEST-15')::uuid::text),
    (md5('demo-pregunta-PEST-16-A')::uuid::text, '0', TRUE, md5('demo-pregunta-PEST-16')::uuid::text),
    (md5('demo-pregunta-PEST-16-B')::uuid::text, '1', FALSE, md5('demo-pregunta-PEST-16')::uuid::text),
    (md5('demo-pregunta-PEST-16-C')::uuid::text, 'f(a)', FALSE, md5('demo-pregunta-PEST-16')::uuid::text),
    (md5('demo-pregunta-PEST-16-D')::uuid::text, '0.5', FALSE, md5('demo-pregunta-PEST-16')::uuid::text),
    (md5('demo-pregunta-PEST-17-A')::uuid::text, '1', TRUE, md5('demo-pregunta-PEST-17')::uuid::text),
    (md5('demo-pregunta-PEST-17-B')::uuid::text, '0', FALSE, md5('demo-pregunta-PEST-17')::uuid::text),
    (md5('demo-pregunta-PEST-17-C')::uuid::text, '100', FALSE, md5('demo-pregunta-PEST-17')::uuid::text),
    (md5('demo-pregunta-PEST-17-D')::uuid::text, 'Infinito', FALSE, md5('demo-pregunta-PEST-17')::uuid::text),
    (md5('demo-pregunta-PEST-18-A')::uuid::text, 'P(X ≤ x)', TRUE, md5('demo-pregunta-PEST-18')::uuid::text),
    (md5('demo-pregunta-PEST-18-B')::uuid::text, 'P(X = x)', FALSE, md5('demo-pregunta-PEST-18')::uuid::text),
    (md5('demo-pregunta-PEST-18-C')::uuid::text, 'P(X > x)', FALSE, md5('demo-pregunta-PEST-18')::uuid::text),
    (md5('demo-pregunta-PEST-18-D')::uuid::text, 'La media de X', FALSE, md5('demo-pregunta-PEST-18')::uuid::text);

CREATE TEMP TABLE demo_quizzes (materia TEXT, unidad INT, id TEXT, nombre TEXT, inicio TIMESTAMPTZ, fin TIMESTAMPTZ) ON COMMIT DROP;
INSERT INTO demo_quizzes VALUES
    ('CINT', 1, md5('demo-quiz-CINT-1')::uuid::text, 'Evaluación de la Unidad 1: Teorema fundamental del cálculo', TIMESTAMPTZ '2026-10-05 08:00:00-06', TIMESTAMPTZ '2026-10-09 22:00:00-06'),
    ('CINT', 2, md5('demo-quiz-CINT-2')::uuid::text, 'Evaluación de la Unidad 2: Métodos de integración e integral indefinida', TIMESTAMPTZ '2026-11-16 08:00:00-06', TIMESTAMPTZ '2026-11-20 22:00:00-06'),
    ('CINT', 3, md5('demo-quiz-CINT-3')::uuid::text, 'Evaluación de la Unidad 3: Aplicaciones de la integral', TIMESTAMPTZ '2026-12-01 08:00:00-06', TIMESTAMPTZ '2026-12-05 22:00:00-06'),
    ('POO', 1, md5('demo-quiz-POO-1')::uuid::text, 'Evaluación de la Unidad 1: Introducción al paradigma de la programación orientada a objetos', TIMESTAMPTZ '2026-10-05 08:00:00-06', TIMESTAMPTZ '2026-10-09 22:00:00-06'),
    ('POO', 2, md5('demo-quiz-POO-2')::uuid::text, 'Evaluación de la Unidad 2: Clases y objetos', TIMESTAMPTZ '2026-11-16 08:00:00-06', TIMESTAMPTZ '2026-11-20 22:00:00-06'),
    ('POO', 3, md5('demo-quiz-POO-3')::uuid::text, 'Evaluación de la Unidad 3: Herencia', TIMESTAMPTZ '2026-12-01 08:00:00-06', TIMESTAMPTZ '2026-12-05 22:00:00-06'),
    ('CONT', 1, md5('demo-quiz-CONT-1')::uuid::text, 'Evaluación de la Unidad 1: Conceptos generales de la contabilidad', TIMESTAMPTZ '2026-10-05 08:00:00-06', TIMESTAMPTZ '2026-10-09 22:00:00-06'),
    ('CONT', 2, md5('demo-quiz-CONT-2')::uuid::text, 'Evaluación de la Unidad 2: Estados financieros', TIMESTAMPTZ '2026-11-16 08:00:00-06', TIMESTAMPTZ '2026-11-20 22:00:00-06'),
    ('CONT', 3, md5('demo-quiz-CONT-3')::uuid::text, 'Evaluación de la Unidad 3: Teoría de la partida doble', TIMESTAMPTZ '2026-12-01 08:00:00-06', TIMESTAMPTZ '2026-12-05 22:00:00-06'),
    ('QUIM', 1, md5('demo-quiz-QUIM-1')::uuid::text, 'Evaluación de la Unidad 1: Teoría cuántica y estructura atómica', TIMESTAMPTZ '2026-10-05 08:00:00-06', TIMESTAMPTZ '2026-10-09 22:00:00-06'),
    ('QUIM', 2, md5('demo-quiz-QUIM-2')::uuid::text, 'Evaluación de la Unidad 2: Elementos químicos y su clasificación', TIMESTAMPTZ '2026-11-16 08:00:00-06', TIMESTAMPTZ '2026-11-20 22:00:00-06'),
    ('QUIM', 3, md5('demo-quiz-QUIM-3')::uuid::text, 'Evaluación de la Unidad 3: Enlaces químicos', TIMESTAMPTZ '2026-12-01 08:00:00-06', TIMESTAMPTZ '2026-12-05 22:00:00-06'),
    ('ALGL', 1, md5('demo-quiz-ALGL-1')::uuid::text, 'Evaluación de la Unidad 1: Números complejos', TIMESTAMPTZ '2026-10-05 08:00:00-06', TIMESTAMPTZ '2026-10-09 22:00:00-06'),
    ('ALGL', 2, md5('demo-quiz-ALGL-2')::uuid::text, 'Evaluación de la Unidad 2: Matrices y determinantes', TIMESTAMPTZ '2026-11-16 08:00:00-06', TIMESTAMPTZ '2026-11-20 22:00:00-06'),
    ('ALGL', 3, md5('demo-quiz-ALGL-3')::uuid::text, 'Evaluación de la Unidad 3: Sistemas de ecuaciones lineales', TIMESTAMPTZ '2026-12-01 08:00:00-06', TIMESTAMPTZ '2026-12-05 22:00:00-06'),
    ('PEST', 1, md5('demo-quiz-PEST-1')::uuid::text, 'Evaluación de la Unidad 1: Estadística descriptiva', TIMESTAMPTZ '2026-10-05 08:00:00-06', TIMESTAMPTZ '2026-10-09 22:00:00-06'),
    ('PEST', 2, md5('demo-quiz-PEST-2')::uuid::text, 'Evaluación de la Unidad 2: Fundamentos de la teoría de probabilidad', TIMESTAMPTZ '2026-11-16 08:00:00-06', TIMESTAMPTZ '2026-11-20 22:00:00-06'),
    ('PEST', 3, md5('demo-quiz-PEST-3')::uuid::text, 'Evaluación de la Unidad 3: Variables aleatorias', TIMESTAMPTZ '2026-12-01 08:00:00-06', TIMESTAMPTZ '2026-12-05 22:00:00-06');

INSERT INTO quiz (id, detalles, fecha_creacion, fecha_inicio, fecha_finalizacion, id_grupo)
SELECT dq.id, dq.nombre, dq.inicio - INTERVAL '4 days', dq.inicio, dq.fin, g.id
FROM demo_quizzes dq
JOIN grupo g ON g.id = md5('demo-grupo-' || dq.materia)::uuid::text;

CREATE TEMP TABLE demo_qxp (id TEXT, id_quiz TEXT, id_pregunta TEXT) ON COMMIT DROP;
INSERT INTO demo_qxp VALUES
    (md5('demo-quiz-CINT-1')::uuid::text || '-' || '01', md5('demo-quiz-CINT-1')::uuid::text, md5('demo-pregunta-CINT-1')::uuid::text),
    (md5('demo-quiz-CINT-1')::uuid::text || '-' || '02', md5('demo-quiz-CINT-1')::uuid::text, md5('demo-pregunta-CINT-2')::uuid::text),
    (md5('demo-quiz-CINT-1')::uuid::text || '-' || '03', md5('demo-quiz-CINT-1')::uuid::text, md5('demo-pregunta-CINT-3')::uuid::text),
    (md5('demo-quiz-CINT-1')::uuid::text || '-' || '04', md5('demo-quiz-CINT-1')::uuid::text, md5('demo-pregunta-CINT-4')::uuid::text),
    (md5('demo-quiz-CINT-1')::uuid::text || '-' || '05', md5('demo-quiz-CINT-1')::uuid::text, md5('demo-pregunta-CINT-5')::uuid::text),
    (md5('demo-quiz-CINT-1')::uuid::text || '-' || '06', md5('demo-quiz-CINT-1')::uuid::text, md5('demo-pregunta-CINT-6')::uuid::text),
    (md5('demo-quiz-CINT-2')::uuid::text || '-' || '01', md5('demo-quiz-CINT-2')::uuid::text, md5('demo-pregunta-CINT-7')::uuid::text),
    (md5('demo-quiz-CINT-2')::uuid::text || '-' || '02', md5('demo-quiz-CINT-2')::uuid::text, md5('demo-pregunta-CINT-8')::uuid::text),
    (md5('demo-quiz-CINT-2')::uuid::text || '-' || '03', md5('demo-quiz-CINT-2')::uuid::text, md5('demo-pregunta-CINT-9')::uuid::text),
    (md5('demo-quiz-CINT-2')::uuid::text || '-' || '04', md5('demo-quiz-CINT-2')::uuid::text, md5('demo-pregunta-CINT-10')::uuid::text),
    (md5('demo-quiz-CINT-2')::uuid::text || '-' || '05', md5('demo-quiz-CINT-2')::uuid::text, md5('demo-pregunta-CINT-11')::uuid::text),
    (md5('demo-quiz-CINT-2')::uuid::text || '-' || '06', md5('demo-quiz-CINT-2')::uuid::text, md5('demo-pregunta-CINT-12')::uuid::text),
    (md5('demo-quiz-CINT-3')::uuid::text || '-' || '01', md5('demo-quiz-CINT-3')::uuid::text, md5('demo-pregunta-CINT-13')::uuid::text),
    (md5('demo-quiz-CINT-3')::uuid::text || '-' || '02', md5('demo-quiz-CINT-3')::uuid::text, md5('demo-pregunta-CINT-14')::uuid::text),
    (md5('demo-quiz-CINT-3')::uuid::text || '-' || '03', md5('demo-quiz-CINT-3')::uuid::text, md5('demo-pregunta-CINT-15')::uuid::text),
    (md5('demo-quiz-CINT-3')::uuid::text || '-' || '04', md5('demo-quiz-CINT-3')::uuid::text, md5('demo-pregunta-CINT-16')::uuid::text),
    (md5('demo-quiz-CINT-3')::uuid::text || '-' || '05', md5('demo-quiz-CINT-3')::uuid::text, md5('demo-pregunta-CINT-17')::uuid::text),
    (md5('demo-quiz-CINT-3')::uuid::text || '-' || '06', md5('demo-quiz-CINT-3')::uuid::text, md5('demo-pregunta-CINT-18')::uuid::text),
    (md5('demo-quiz-POO-1')::uuid::text || '-' || '01', md5('demo-quiz-POO-1')::uuid::text, md5('demo-pregunta-POO-1')::uuid::text),
    (md5('demo-quiz-POO-1')::uuid::text || '-' || '02', md5('demo-quiz-POO-1')::uuid::text, md5('demo-pregunta-POO-2')::uuid::text),
    (md5('demo-quiz-POO-1')::uuid::text || '-' || '03', md5('demo-quiz-POO-1')::uuid::text, md5('demo-pregunta-POO-3')::uuid::text),
    (md5('demo-quiz-POO-1')::uuid::text || '-' || '04', md5('demo-quiz-POO-1')::uuid::text, md5('demo-pregunta-POO-4')::uuid::text),
    (md5('demo-quiz-POO-1')::uuid::text || '-' || '05', md5('demo-quiz-POO-1')::uuid::text, md5('demo-pregunta-POO-5')::uuid::text),
    (md5('demo-quiz-POO-1')::uuid::text || '-' || '06', md5('demo-quiz-POO-1')::uuid::text, md5('demo-pregunta-POO-6')::uuid::text),
    (md5('demo-quiz-POO-2')::uuid::text || '-' || '01', md5('demo-quiz-POO-2')::uuid::text, md5('demo-pregunta-POO-7')::uuid::text),
    (md5('demo-quiz-POO-2')::uuid::text || '-' || '02', md5('demo-quiz-POO-2')::uuid::text, md5('demo-pregunta-POO-8')::uuid::text),
    (md5('demo-quiz-POO-2')::uuid::text || '-' || '03', md5('demo-quiz-POO-2')::uuid::text, md5('demo-pregunta-POO-9')::uuid::text),
    (md5('demo-quiz-POO-2')::uuid::text || '-' || '04', md5('demo-quiz-POO-2')::uuid::text, md5('demo-pregunta-POO-10')::uuid::text),
    (md5('demo-quiz-POO-2')::uuid::text || '-' || '05', md5('demo-quiz-POO-2')::uuid::text, md5('demo-pregunta-POO-11')::uuid::text),
    (md5('demo-quiz-POO-2')::uuid::text || '-' || '06', md5('demo-quiz-POO-2')::uuid::text, md5('demo-pregunta-POO-12')::uuid::text),
    (md5('demo-quiz-POO-3')::uuid::text || '-' || '01', md5('demo-quiz-POO-3')::uuid::text, md5('demo-pregunta-POO-13')::uuid::text),
    (md5('demo-quiz-POO-3')::uuid::text || '-' || '02', md5('demo-quiz-POO-3')::uuid::text, md5('demo-pregunta-POO-14')::uuid::text),
    (md5('demo-quiz-POO-3')::uuid::text || '-' || '03', md5('demo-quiz-POO-3')::uuid::text, md5('demo-pregunta-POO-15')::uuid::text),
    (md5('demo-quiz-POO-3')::uuid::text || '-' || '04', md5('demo-quiz-POO-3')::uuid::text, md5('demo-pregunta-POO-16')::uuid::text),
    (md5('demo-quiz-POO-3')::uuid::text || '-' || '05', md5('demo-quiz-POO-3')::uuid::text, md5('demo-pregunta-POO-17')::uuid::text),
    (md5('demo-quiz-POO-3')::uuid::text || '-' || '06', md5('demo-quiz-POO-3')::uuid::text, md5('demo-pregunta-POO-18')::uuid::text),
    (md5('demo-quiz-CONT-1')::uuid::text || '-' || '01', md5('demo-quiz-CONT-1')::uuid::text, md5('demo-pregunta-CONT-1')::uuid::text),
    (md5('demo-quiz-CONT-1')::uuid::text || '-' || '02', md5('demo-quiz-CONT-1')::uuid::text, md5('demo-pregunta-CONT-2')::uuid::text),
    (md5('demo-quiz-CONT-1')::uuid::text || '-' || '03', md5('demo-quiz-CONT-1')::uuid::text, md5('demo-pregunta-CONT-3')::uuid::text),
    (md5('demo-quiz-CONT-1')::uuid::text || '-' || '04', md5('demo-quiz-CONT-1')::uuid::text, md5('demo-pregunta-CONT-4')::uuid::text),
    (md5('demo-quiz-CONT-1')::uuid::text || '-' || '05', md5('demo-quiz-CONT-1')::uuid::text, md5('demo-pregunta-CONT-5')::uuid::text),
    (md5('demo-quiz-CONT-1')::uuid::text || '-' || '06', md5('demo-quiz-CONT-1')::uuid::text, md5('demo-pregunta-CONT-6')::uuid::text),
    (md5('demo-quiz-CONT-2')::uuid::text || '-' || '01', md5('demo-quiz-CONT-2')::uuid::text, md5('demo-pregunta-CONT-7')::uuid::text),
    (md5('demo-quiz-CONT-2')::uuid::text || '-' || '02', md5('demo-quiz-CONT-2')::uuid::text, md5('demo-pregunta-CONT-8')::uuid::text),
    (md5('demo-quiz-CONT-2')::uuid::text || '-' || '03', md5('demo-quiz-CONT-2')::uuid::text, md5('demo-pregunta-CONT-9')::uuid::text),
    (md5('demo-quiz-CONT-2')::uuid::text || '-' || '04', md5('demo-quiz-CONT-2')::uuid::text, md5('demo-pregunta-CONT-10')::uuid::text),
    (md5('demo-quiz-CONT-2')::uuid::text || '-' || '05', md5('demo-quiz-CONT-2')::uuid::text, md5('demo-pregunta-CONT-11')::uuid::text),
    (md5('demo-quiz-CONT-2')::uuid::text || '-' || '06', md5('demo-quiz-CONT-2')::uuid::text, md5('demo-pregunta-CONT-12')::uuid::text),
    (md5('demo-quiz-CONT-3')::uuid::text || '-' || '01', md5('demo-quiz-CONT-3')::uuid::text, md5('demo-pregunta-CONT-13')::uuid::text),
    (md5('demo-quiz-CONT-3')::uuid::text || '-' || '02', md5('demo-quiz-CONT-3')::uuid::text, md5('demo-pregunta-CONT-14')::uuid::text),
    (md5('demo-quiz-CONT-3')::uuid::text || '-' || '03', md5('demo-quiz-CONT-3')::uuid::text, md5('demo-pregunta-CONT-15')::uuid::text),
    (md5('demo-quiz-CONT-3')::uuid::text || '-' || '04', md5('demo-quiz-CONT-3')::uuid::text, md5('demo-pregunta-CONT-16')::uuid::text),
    (md5('demo-quiz-CONT-3')::uuid::text || '-' || '05', md5('demo-quiz-CONT-3')::uuid::text, md5('demo-pregunta-CONT-17')::uuid::text),
    (md5('demo-quiz-CONT-3')::uuid::text || '-' || '06', md5('demo-quiz-CONT-3')::uuid::text, md5('demo-pregunta-CONT-18')::uuid::text),
    (md5('demo-quiz-QUIM-1')::uuid::text || '-' || '01', md5('demo-quiz-QUIM-1')::uuid::text, md5('demo-pregunta-QUIM-1')::uuid::text),
    (md5('demo-quiz-QUIM-1')::uuid::text || '-' || '02', md5('demo-quiz-QUIM-1')::uuid::text, md5('demo-pregunta-QUIM-2')::uuid::text),
    (md5('demo-quiz-QUIM-1')::uuid::text || '-' || '03', md5('demo-quiz-QUIM-1')::uuid::text, md5('demo-pregunta-QUIM-3')::uuid::text),
    (md5('demo-quiz-QUIM-1')::uuid::text || '-' || '04', md5('demo-quiz-QUIM-1')::uuid::text, md5('demo-pregunta-QUIM-4')::uuid::text),
    (md5('demo-quiz-QUIM-1')::uuid::text || '-' || '05', md5('demo-quiz-QUIM-1')::uuid::text, md5('demo-pregunta-QUIM-5')::uuid::text),
    (md5('demo-quiz-QUIM-1')::uuid::text || '-' || '06', md5('demo-quiz-QUIM-1')::uuid::text, md5('demo-pregunta-QUIM-6')::uuid::text),
    (md5('demo-quiz-QUIM-2')::uuid::text || '-' || '01', md5('demo-quiz-QUIM-2')::uuid::text, md5('demo-pregunta-QUIM-7')::uuid::text),
    (md5('demo-quiz-QUIM-2')::uuid::text || '-' || '02', md5('demo-quiz-QUIM-2')::uuid::text, md5('demo-pregunta-QUIM-8')::uuid::text),
    (md5('demo-quiz-QUIM-2')::uuid::text || '-' || '03', md5('demo-quiz-QUIM-2')::uuid::text, md5('demo-pregunta-QUIM-9')::uuid::text),
    (md5('demo-quiz-QUIM-2')::uuid::text || '-' || '04', md5('demo-quiz-QUIM-2')::uuid::text, md5('demo-pregunta-QUIM-10')::uuid::text),
    (md5('demo-quiz-QUIM-2')::uuid::text || '-' || '05', md5('demo-quiz-QUIM-2')::uuid::text, md5('demo-pregunta-QUIM-11')::uuid::text),
    (md5('demo-quiz-QUIM-2')::uuid::text || '-' || '06', md5('demo-quiz-QUIM-2')::uuid::text, md5('demo-pregunta-QUIM-12')::uuid::text),
    (md5('demo-quiz-QUIM-3')::uuid::text || '-' || '01', md5('demo-quiz-QUIM-3')::uuid::text, md5('demo-pregunta-QUIM-13')::uuid::text),
    (md5('demo-quiz-QUIM-3')::uuid::text || '-' || '02', md5('demo-quiz-QUIM-3')::uuid::text, md5('demo-pregunta-QUIM-14')::uuid::text),
    (md5('demo-quiz-QUIM-3')::uuid::text || '-' || '03', md5('demo-quiz-QUIM-3')::uuid::text, md5('demo-pregunta-QUIM-15')::uuid::text),
    (md5('demo-quiz-QUIM-3')::uuid::text || '-' || '04', md5('demo-quiz-QUIM-3')::uuid::text, md5('demo-pregunta-QUIM-16')::uuid::text),
    (md5('demo-quiz-QUIM-3')::uuid::text || '-' || '05', md5('demo-quiz-QUIM-3')::uuid::text, md5('demo-pregunta-QUIM-17')::uuid::text),
    (md5('demo-quiz-QUIM-3')::uuid::text || '-' || '06', md5('demo-quiz-QUIM-3')::uuid::text, md5('demo-pregunta-QUIM-18')::uuid::text),
    (md5('demo-quiz-ALGL-1')::uuid::text || '-' || '01', md5('demo-quiz-ALGL-1')::uuid::text, md5('demo-pregunta-ALGL-1')::uuid::text),
    (md5('demo-quiz-ALGL-1')::uuid::text || '-' || '02', md5('demo-quiz-ALGL-1')::uuid::text, md5('demo-pregunta-ALGL-2')::uuid::text),
    (md5('demo-quiz-ALGL-1')::uuid::text || '-' || '03', md5('demo-quiz-ALGL-1')::uuid::text, md5('demo-pregunta-ALGL-3')::uuid::text),
    (md5('demo-quiz-ALGL-1')::uuid::text || '-' || '04', md5('demo-quiz-ALGL-1')::uuid::text, md5('demo-pregunta-ALGL-4')::uuid::text),
    (md5('demo-quiz-ALGL-1')::uuid::text || '-' || '05', md5('demo-quiz-ALGL-1')::uuid::text, md5('demo-pregunta-ALGL-5')::uuid::text),
    (md5('demo-quiz-ALGL-1')::uuid::text || '-' || '06', md5('demo-quiz-ALGL-1')::uuid::text, md5('demo-pregunta-ALGL-6')::uuid::text),
    (md5('demo-quiz-ALGL-2')::uuid::text || '-' || '01', md5('demo-quiz-ALGL-2')::uuid::text, md5('demo-pregunta-ALGL-7')::uuid::text),
    (md5('demo-quiz-ALGL-2')::uuid::text || '-' || '02', md5('demo-quiz-ALGL-2')::uuid::text, md5('demo-pregunta-ALGL-8')::uuid::text),
    (md5('demo-quiz-ALGL-2')::uuid::text || '-' || '03', md5('demo-quiz-ALGL-2')::uuid::text, md5('demo-pregunta-ALGL-9')::uuid::text),
    (md5('demo-quiz-ALGL-2')::uuid::text || '-' || '04', md5('demo-quiz-ALGL-2')::uuid::text, md5('demo-pregunta-ALGL-10')::uuid::text),
    (md5('demo-quiz-ALGL-2')::uuid::text || '-' || '05', md5('demo-quiz-ALGL-2')::uuid::text, md5('demo-pregunta-ALGL-11')::uuid::text),
    (md5('demo-quiz-ALGL-2')::uuid::text || '-' || '06', md5('demo-quiz-ALGL-2')::uuid::text, md5('demo-pregunta-ALGL-12')::uuid::text),
    (md5('demo-quiz-ALGL-3')::uuid::text || '-' || '01', md5('demo-quiz-ALGL-3')::uuid::text, md5('demo-pregunta-ALGL-13')::uuid::text),
    (md5('demo-quiz-ALGL-3')::uuid::text || '-' || '02', md5('demo-quiz-ALGL-3')::uuid::text, md5('demo-pregunta-ALGL-14')::uuid::text),
    (md5('demo-quiz-ALGL-3')::uuid::text || '-' || '03', md5('demo-quiz-ALGL-3')::uuid::text, md5('demo-pregunta-ALGL-15')::uuid::text),
    (md5('demo-quiz-ALGL-3')::uuid::text || '-' || '04', md5('demo-quiz-ALGL-3')::uuid::text, md5('demo-pregunta-ALGL-16')::uuid::text),
    (md5('demo-quiz-ALGL-3')::uuid::text || '-' || '05', md5('demo-quiz-ALGL-3')::uuid::text, md5('demo-pregunta-ALGL-17')::uuid::text),
    (md5('demo-quiz-ALGL-3')::uuid::text || '-' || '06', md5('demo-quiz-ALGL-3')::uuid::text, md5('demo-pregunta-ALGL-18')::uuid::text),
    (md5('demo-quiz-PEST-1')::uuid::text || '-' || '01', md5('demo-quiz-PEST-1')::uuid::text, md5('demo-pregunta-PEST-1')::uuid::text),
    (md5('demo-quiz-PEST-1')::uuid::text || '-' || '02', md5('demo-quiz-PEST-1')::uuid::text, md5('demo-pregunta-PEST-2')::uuid::text),
    (md5('demo-quiz-PEST-1')::uuid::text || '-' || '03', md5('demo-quiz-PEST-1')::uuid::text, md5('demo-pregunta-PEST-3')::uuid::text),
    (md5('demo-quiz-PEST-1')::uuid::text || '-' || '04', md5('demo-quiz-PEST-1')::uuid::text, md5('demo-pregunta-PEST-4')::uuid::text),
    (md5('demo-quiz-PEST-1')::uuid::text || '-' || '05', md5('demo-quiz-PEST-1')::uuid::text, md5('demo-pregunta-PEST-5')::uuid::text),
    (md5('demo-quiz-PEST-1')::uuid::text || '-' || '06', md5('demo-quiz-PEST-1')::uuid::text, md5('demo-pregunta-PEST-6')::uuid::text),
    (md5('demo-quiz-PEST-2')::uuid::text || '-' || '01', md5('demo-quiz-PEST-2')::uuid::text, md5('demo-pregunta-PEST-7')::uuid::text),
    (md5('demo-quiz-PEST-2')::uuid::text || '-' || '02', md5('demo-quiz-PEST-2')::uuid::text, md5('demo-pregunta-PEST-8')::uuid::text),
    (md5('demo-quiz-PEST-2')::uuid::text || '-' || '03', md5('demo-quiz-PEST-2')::uuid::text, md5('demo-pregunta-PEST-9')::uuid::text),
    (md5('demo-quiz-PEST-2')::uuid::text || '-' || '04', md5('demo-quiz-PEST-2')::uuid::text, md5('demo-pregunta-PEST-10')::uuid::text),
    (md5('demo-quiz-PEST-2')::uuid::text || '-' || '05', md5('demo-quiz-PEST-2')::uuid::text, md5('demo-pregunta-PEST-11')::uuid::text),
    (md5('demo-quiz-PEST-2')::uuid::text || '-' || '06', md5('demo-quiz-PEST-2')::uuid::text, md5('demo-pregunta-PEST-12')::uuid::text),
    (md5('demo-quiz-PEST-3')::uuid::text || '-' || '01', md5('demo-quiz-PEST-3')::uuid::text, md5('demo-pregunta-PEST-13')::uuid::text),
    (md5('demo-quiz-PEST-3')::uuid::text || '-' || '02', md5('demo-quiz-PEST-3')::uuid::text, md5('demo-pregunta-PEST-14')::uuid::text),
    (md5('demo-quiz-PEST-3')::uuid::text || '-' || '03', md5('demo-quiz-PEST-3')::uuid::text, md5('demo-pregunta-PEST-15')::uuid::text),
    (md5('demo-quiz-PEST-3')::uuid::text || '-' || '04', md5('demo-quiz-PEST-3')::uuid::text, md5('demo-pregunta-PEST-16')::uuid::text),
    (md5('demo-quiz-PEST-3')::uuid::text || '-' || '05', md5('demo-quiz-PEST-3')::uuid::text, md5('demo-pregunta-PEST-17')::uuid::text),
    (md5('demo-quiz-PEST-3')::uuid::text || '-' || '06', md5('demo-quiz-PEST-3')::uuid::text, md5('demo-pregunta-PEST-18')::uuid::text);

INSERT INTO quiz_x_pregunta (id, id_quiz, id_pregunta)
SELECT x.id, x.id_quiz, x.id_pregunta
FROM demo_qxp x
WHERE EXISTS (SELECT 1 FROM quiz qz WHERE qz.id = x.id_quiz);

-- 8. Intentos y respuestas -----------------------------------------------------
-- Cada alumno tiene un nivel estable (60 a 95 % de aciertos), ajustado por la
-- dificultad de la materia y una ligera mejora entre unidades. Alrededor del 7 %
-- no entrega cada quiz y un alumno de cada diez cambia de pantalla con frecuencia.
CREATE TEMP TABLE demo_intentos ON COMMIT DROP AS
SELECT md5('demo-intento-' || qz.id || ga.id_alumno)::uuid::text AS id,
       qz.id AS id_quiz,
       ga.id_alumno,
       dq.unidad,
       m.dificultad,
       qz.fecha_inicio
           + ((abs(hashtext(qz.id || ga.id_alumno || 'dia')) % 4) * INTERVAL '1 day')
           + ((abs(hashtext(qz.id || ga.id_alumno || 'hora')) % 600) * INTERVAL '1 minute') AS inicio,
       (7 + abs(hashtext(qz.id || ga.id_alumno || 'duracion')) % 17) * INTERVAL '1 minute'
           + (abs(hashtext(qz.id || ga.id_alumno || 'seg')) % 60) * INTERVAL '1 second' AS duracion
FROM quiz qz
JOIN demo_quizzes dq ON dq.id = qz.id
JOIN demo_materias m ON m.clave = dq.materia
JOIN grupos_alumnos ga ON ga.id_grupo = qz.id_grupo
WHERE abs(hashtext(qz.id || ga.id_alumno || 'entrega')) % 100 >= 7;

INSERT INTO intentos (id, id_quiz, id_alumno, fecha_inicio, fecha_envio)
SELECT id, id_quiz, id_alumno, inicio, inicio + duracion
FROM demo_intentos;

WITH base AS (
    SELECT di.id AS id_intento,
           di.id_alumno,
           qp.id_pregunta,
           LEAST(0.97, GREATEST(0.25,
               0.60 + (abs(hashtext(di.id_alumno || 'nivel')) % 36) / 100.0
               + di.dificultad
               + (di.unidad - 1) * 0.025)) AS prob,
           abs(hashtext(di.id || qp.id_pregunta || 'acierto')) % 1000 / 1000.0 AS azar,
           abs(hashtext(di.id || qp.id_pregunta || 'blanco')) % 40 = 0 AS en_blanco,
           abs(hashtext(di.id_alumno || 'foco')) % 10 = 0 AS distraido,
           abs(hashtext(di.id || qp.id_pregunta || 'pantalla')) % 100 AS azar_pantalla
    FROM demo_intentos di
    JOIN quiz_x_pregunta qp ON qp.id_quiz = di.id_quiz
),
respuesta AS (
    SELECT b.*,
           CASE WHEN b.en_blanco THEN NULL
                WHEN b.azar < b.prob THEN (
                    SELECT o.id FROM opciones o
                    WHERE o.id_pregunta = b.id_pregunta AND o.es_correcta)
                ELSE (
                    SELECT o.id FROM opciones o
                    WHERE o.id_pregunta = b.id_pregunta AND NOT o.es_correcta
                    ORDER BY md5(o.id || b.id_intento)
                    LIMIT 1)
           END AS id_opcion
    FROM base b
)
INSERT INTO detalles_intentos (id, id_intento, id_pregunta, id_opcion, cambios_pantalla, es_correcto)
SELECT md5('demo-detalle-' || r.id_intento || r.id_pregunta)::uuid::text,
       r.id_intento,
       r.id_pregunta,
       r.id_opcion,
       CASE WHEN r.distraido AND r.azar_pantalla < 30 THEN 1 + r.azar_pantalla % 2
            WHEN r.azar_pantalla < 3 THEN 1
            ELSE 0 END,
       CASE WHEN r.id_opcion IS NULL THEN FALSE
            ELSE (SELECT o.es_correcta FROM opciones o WHERE o.id = r.id_opcion) END
FROM respuesta r;

-- Promedio general de cada alumno de la lista (calificación de 0 a 100).
UPDATE alumnos a
SET promedio_general = s.promedio
FROM (
    SELECT i.id_alumno,
           ROUND(AVG(cal)::numeric, 1)::real AS promedio
    FROM (
        SELECT i.id_alumno, i.id,
               100.0 * COUNT(*) FILTER (WHERE d.es_correcto) / COUNT(*) AS cal
        FROM intentos i
        JOIN detalles_intentos d ON d.id_intento = i.id
        GROUP BY i.id_alumno, i.id
    ) i
    GROUP BY i.id_alumno
) s
WHERE a.id = s.id_alumno;
