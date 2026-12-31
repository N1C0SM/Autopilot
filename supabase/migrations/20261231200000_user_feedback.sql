-- Sugerencias (decisión del dueño, 31-12-2026): lo que la gente pide desde Ajustes y por qué cancela. Solo lo leen los admins.
CREATE TABLE IF NOT EXISTS public.user_feedback (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  kind text NOT NULL CHECK (kind IN ('idea', 'bug', 'other', 'cancel')),
  reason text CHECK (reason IN ('price', 'use', 'missing', 'bug', 'other')),
  message text NOT NULL DEFAULT '' CHECK (char_length(message) <= 1000),
  read_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (reason IS NOT NULL OR message <> '')
);
CREATE INDEX IF NOT EXISTS user_feedback_created ON public.user_feedback (created_at DESC);
CREATE INDEX IF NOT EXISTS user_feedback_user ON public.user_feedback (user_id, created_at DESC);
ALTER TABLE public.user_feedback ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.user_feedback FROM anon, authenticated;
GRANT SELECT, UPDATE (read_at) ON public.user_feedback TO authenticated;
DROP POLICY IF EXISTS "admins read feedback" ON public.user_feedback;
CREATE POLICY "admins read feedback" ON public.user_feedback FOR SELECT TO authenticated USING (public.has_role((SELECT auth.uid()), 'admin'::public.app_role));
DROP POLICY IF EXISTS "admins mark feedback" ON public.user_feedback;
CREATE POLICY "admins mark feedback" ON public.user_feedback FOR UPDATE TO authenticated
  USING (public.has_role((SELECT auth.uid()), 'admin'::public.app_role)) WITH CHECK (public.has_role((SELECT auth.uid()), 'admin'::public.app_role));

-- La única forma de escribir: siempre como uno mismo y diez al día como mucho. Avisa a los admins.
CREATE OR REPLACE FUNCTION public.send_feedback(_kind text, _reason text DEFAULT NULL, _message text DEFAULT '')
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  _uid uuid := auth.uid();
  _text text := left(btrim(coalesce(_message, '')), 1000);
BEGIN
  IF _uid IS NULL THEN RAISE EXCEPTION 'not_authenticated'; END IF;
  IF _reason IS NULL AND _text = '' THEN RETURN false; END IF;
  IF (SELECT count(*) FROM public.user_feedback f WHERE f.user_id = _uid AND f.created_at > now() - interval '1 day') >= 10 THEN RAISE EXCEPTION 'too_many'; END IF;
  INSERT INTO public.user_feedback (user_id, kind, reason, message) VALUES (_uid, _kind, _reason, _text);
  INSERT INTO public.notifications (user_id, type, title, message)
  SELECT DISTINCT r.user_id, 'feedback', CASE WHEN _kind = 'cancel' THEN 'Alguien ha dicho por qué cancela' ELSE 'Nueva sugerencia' END,
    coalesce(nullif(left(_text, 140), ''), 'La tienes en Admin → Sugerencias.')
  FROM public.user_roles r WHERE r.role = 'admin'::public.app_role;
  RETURN true;
END $$;
REVOKE EXECUTE ON FUNCTION public.send_feedback(text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.send_feedback(text, text, text) TO authenticated;
