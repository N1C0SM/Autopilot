-- Retos propios (decisión del dueño, 31-12-2026): cada cuenta guarda los suyos en una sola fila; nadie más los ve.
CREATE TABLE IF NOT EXISTS public.user_challenges (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  items jsonb NOT NULL DEFAULT '[]'::jsonb CHECK (jsonb_typeof(items) = 'array' AND pg_column_size(items) < 20000),
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.user_challenges ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.user_challenges FROM anon;
GRANT SELECT, INSERT, UPDATE ON public.user_challenges TO authenticated;
DROP POLICY IF EXISTS "own challenges" ON public.user_challenges;
CREATE POLICY "own challenges" ON public.user_challenges FOR ALL TO authenticated
  USING (user_id = (SELECT auth.uid())) WITH CHECK (user_id = (SELECT auth.uid()));
