-- Cambios de pantalla de la pregunta que el alumno tiene abierta y aún no
-- responde. Se acumulan en el servidor al momento para que recargar o salir del
-- quiz no los borre; al responder pasan al detalle de esa pregunta.
ALTER TABLE intentos
    ADD COLUMN IF NOT EXISTS cambios_pantalla_actual INTEGER NOT NULL DEFAULT 0;
