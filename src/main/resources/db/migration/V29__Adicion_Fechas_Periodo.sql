ALTER TABLE periodos
ADD COLUMN IF NOT EXISTS fecha_inicio DATE,
ADD COLUMN IF NOT EXISTS fecha_fin DATE;

update periodos
set fecha_inicio = '2026-08-01', fecha_fin = '2026-12-31'
where id = 'PRIMERO';