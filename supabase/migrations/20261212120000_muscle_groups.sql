-- ─── Grupos musculares de la biblioteca (Admin → Ejercicios) ───
-- Hasta ahora la lista del formulario era una constante del código (`MUSCLE_GROUPS`).
-- Pasa a ser un catálogo editable por el admin: añadir, renombrar, ordenar y eliminar.
-- `exercises.muscle_group` sigue siendo texto (las rutinas antiguas no se tocan); al
-- renombrar o eliminar un grupo, el admin actualiza también esos ejercicios.

CREATE TABLE IF NOT EXISTS public.muscle_groups (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  slug text NOT NULL UNIQUE,
  name text NOT NULL UNIQUE,
  sort integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS muscle_groups_sort_idx ON public.muscle_groups (sort, name);

ALTER TABLE public.muscle_groups ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated can view muscle groups" ON public.muscle_groups;
CREATE POLICY "Authenticated can view muscle groups"
  ON public.muscle_groups FOR SELECT TO authenticated USING (true);

DROP POLICY IF EXISTS "Admins manage muscle groups" ON public.muscle_groups;
CREATE POLICY "Admins manage muscle groups"
  ON public.muscle_groups FOR ALL TO authenticated
  USING (public.has_role(auth.uid(), 'admin'::public.app_role))
  WITH CHECK (public.has_role(auth.uid(), 'admin'::public.app_role));

GRANT SELECT ON public.muscle_groups TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.muscle_groups TO authenticated;
GRANT ALL ON public.muscle_groups TO service_role;

-- Semilla: los grupos de siempre + «Abdominales» (12-2026). «Core» se conserva para que los
-- ejercicios antiguos que lo usan sigan teniendo su grupo hasta que el admin los recatalogue.
INSERT INTO public.muscle_groups (slug, name, sort) VALUES
  ('pecho', 'Pecho', 10),
  ('espalda', 'Espalda', 20),
  ('hombros', 'Hombros', 30),
  ('biceps', 'Bíceps', 40),
  ('triceps', 'Tríceps', 50),
  ('antebrazos', 'Antebrazos', 60),
  ('abdominales', 'Abdominales', 70),
  ('cuadriceps', 'Cuádriceps', 80),
  ('isquiotibiales', 'Isquiotibiales', 90),
  ('gluteos', 'Glúteos', 100),
  ('gemelos', 'Gemelos', 110),
  ('cuerpo-completo', 'Cuerpo completo', 120),
  ('cardio', 'Cardio', 130),
  ('piernas', 'Piernas', 140),
  ('trapecios', 'Trapecios', 150),
  ('romboides', 'Romboides', 160),
  ('lumbares', 'Lumbares', 170),
  ('serrato', 'Serrato', 180),
  ('aductores', 'Aductores', 190),
  ('abductores', 'Abductores', 200),
  ('cuello', 'Cuello', 210),
  ('core', 'Core', 220),
  ('otro', 'Otro', 230)
ON CONFLICT (slug) DO NOTHING;
