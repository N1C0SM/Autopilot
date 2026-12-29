-- Rutinas de la comunidad administradas desde Admin → Rutinas: publicadas (`is_public`) o en borrador.
-- En producción la tabla no llegó a crearse (20261201000000 y 20261218120000): aquí se crea entera, sin rutinas de ejemplo.
-- La primera vez que el admin abre la pantalla con la tabla vacía, la app o la web guardan las siete de Autopilot.
CREATE TABLE IF NOT EXISTS public.routine_templates (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL,
  description text,
  days jsonb NOT NULL DEFAULT '[]'::jsonb,
  is_public boolean NOT NULL DEFAULT false,
  cover_url text,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.routine_templates ADD COLUMN IF NOT EXISTS cover_url text;
ALTER TABLE public.routine_templates ALTER COLUMN is_public SET DEFAULT false;
ALTER TABLE public.routine_templates ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS routine_templates_read ON public.routine_templates;
CREATE POLICY routine_templates_read ON public.routine_templates
  FOR SELECT TO authenticated USING (is_public);
DROP POLICY IF EXISTS routine_templates_admin ON public.routine_templates;
CREATE POLICY routine_templates_admin ON public.routine_templates
  FOR ALL TO authenticated
  USING (public.has_role(auth.uid(), 'admin'::public.app_role))
  WITH CHECK (public.has_role(auth.uid(), 'admin'::public.app_role));

REVOKE ALL ON public.routine_templates FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.routine_templates TO authenticated;
GRANT ALL ON public.routine_templates TO service_role;
