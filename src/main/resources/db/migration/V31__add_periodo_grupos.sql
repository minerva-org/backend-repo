-- Agregar la referencia al periodo académico
ALTER TABLE grupo
ADD COLUMN id_periodo VARCHAR(255);

-- Asignar los grupos existentes al periodo actual
UPDATE grupo
SET id_periodo = 'PRIMERO';

-- Hacer obligatoria la relación
ALTER TABLE grupo
ALTER COLUMN id_periodo SET NOT NULL;

-- Crear la llave foránea
ALTER TABLE grupo
ADD CONSTRAINT fk_grupo_periodo
FOREIGN KEY (id_periodo)
REFERENCES periodos(id);

-- Eliminar el antiguo campo semestre
ALTER TABLE grupo
DROP COLUMN semestre;