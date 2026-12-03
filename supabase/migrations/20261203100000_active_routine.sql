-- Biblioteca de rutinas propias sincronizada entre web, iPhone y Mac.
-- `routines_json` (lista de DayPlan con routine_id y routine_name; cada rutina son las sesiones que
-- comparten routine_id) ya se creó en 20261202000000_user_routines.sql; se asegura por si acaso.
-- `active_routine_id` guarda qué rutina se aplicó por última vez («En tu plan»).
-- Misma fila y mismo dueño que el plan: la RLS de training_plan ya cubre ambas columnas.

ALTER TABLE public.training_plan
  ADD COLUMN IF NOT EXISTS routines_json jsonb NOT NULL DEFAULT '[]'::jsonb;

ALTER TABLE public.training_plan
  ADD COLUMN IF NOT EXISTS active_routine_id text;
