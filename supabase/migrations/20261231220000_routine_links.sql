-- Una rutina se puede mandar por enlace a cualquiera que tenga Autopilot, sin ser amigos (decisión del dueño, 31-12-2026).
-- Quien lo abre la recibe en Entreno igual que si se la pasara un amigo («… te pasa esta rutina»). Nunca lleva los kilos.

CREATE TABLE IF NOT EXISTS public.routine_links (
  code text PRIMARY KEY DEFAULT upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 12)),
  owner uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  name text NOT NULL,
  days jsonb NOT NULL,
  cover_url text,
  print text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (owner, print)
);
ALTER TABLE public.routine_links ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.routine_links FROM anon, authenticated;
GRANT ALL ON public.routine_links TO service_role;

-- Recibida por enlace: se ve aunque no seáis amigos.
ALTER TABLE public.routine_shares ADD COLUMN IF NOT EXISTS by_link boolean NOT NULL DEFAULT false;

-- El enlace de una rutina tuya. La misma rutina, siempre el mismo.
CREATE OR REPLACE FUNCTION public.create_routine_link(_name text, _days jsonb, _cover text DEFAULT NULL)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  _me uuid := auth.uid();
  _clean jsonb;
  _print text;
  _code text;
BEGIN
  IF _me IS NULL THEN RAISE EXCEPTION 'not_authenticated'; END IF;
  _name := left(coalesce(nullif(trim(_name), ''), 'Rutina'), 60);
  IF jsonb_typeof(_days) IS DISTINCT FROM 'array' OR pg_column_size(_days) > 200000 THEN RAISE EXCEPTION 'invalid_routine'; END IF;
  IF jsonb_array_length(_days) NOT BETWEEN 1 AND 7 OR EXISTS (SELECT 1 FROM jsonb_array_elements(_days) d
     WHERE jsonb_typeof(d->'exercises') IS DISTINCT FROM 'array' OR d->'exercises' = '[]'::jsonb) THEN RAISE EXCEPTION 'invalid_routine'; END IF;
  IF _cover IS NOT NULL AND (_cover !~ '^https://' OR position('/avatars/' || _me::text || '/' IN _cover) = 0) THEN _cover := NULL; END IF;
  _clean := public.clean_routine_days(_days, _name);
  _print := public.routine_print(_clean);
  PERFORM pg_advisory_xact_lock(hashtextextended(_me::text, 2));
  UPDATE public.routine_links l SET name = _name, days = _clean, cover_url = _cover WHERE l.owner = _me AND l.print = _print RETURNING l.code INTO _code;
  IF _code IS NOT NULL THEN RETURN _code; END IF;
  IF (SELECT count(*) FROM public.routine_links l WHERE l.owner = _me) >= 100 THEN RAISE EXCEPTION 'too_many'; END IF;
  INSERT INTO public.routine_links (owner, name, days, cover_url, print) VALUES (_me, _name, _clean, _cover, _print) RETURNING code INTO _code;
  RETURN _code;
END;
$$;

-- Lo que enseña la página del enlace, también sin cuenta: la rutina y el nombre de quien la manda si lo deja ver.
CREATE OR REPLACE FUNCTION public.get_routine_link(_code text)
RETURNS TABLE (from_name text, name text, days jsonb, cover_url text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT CASE WHEN p.name_public AND coalesce(trim(p.name), '') <> '' THEN split_part(trim(p.name), ' ', 1) END, l.name, l.days, l.cover_url
  FROM public.routine_links l LEFT JOIN public.profiles p ON p.user_id = l.owner WHERE l.code = upper(trim(_code));
$$;

-- Abrirlo con tu cuenta: te espera en Entreno. «added», «mine» (es tuya), «have» (ya la guardaste) o «missing».
CREATE OR REPLACE FUNCTION public.claim_routine_link(_code text)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  _me uuid := auth.uid();
  _link public.routine_links;
BEGIN
  IF _me IS NULL THEN RAISE EXCEPTION 'not_authenticated'; END IF;
  SELECT * INTO _link FROM public.routine_links l WHERE l.code = upper(trim(_code));
  IF NOT FOUND THEN RETURN 'missing'; END IF;
  IF _link.owner = _me THEN RETURN 'mine'; END IF;
  IF EXISTS (SELECT 1 FROM public.routine_shares s WHERE s.from_user = _link.owner AND s.to_user = _me AND s.print = _link.print AND s.accepted) THEN RETURN 'have'; END IF;
  INSERT INTO public.routine_shares (from_user, to_user, name, days, cover_url, print, by_link)
  VALUES (_link.owner, _me, _link.name, _link.days, _link.cover_url, _link.print, true)
  ON CONFLICT (from_user, to_user, print) DO UPDATE SET by_link = true, created_at = now();
  RETURN 'added';
END;
$$;

CREATE OR REPLACE FUNCTION public.my_shared_routines()
RETURNS TABLE (id uuid, from_name text, name text, days jsonb, cover_url text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT s.id, CASE WHEN coalesce(trim(p.name), '') = '' THEN CASE WHEN f.user_a IS NULL THEN 'Alguien' ELSE 'Un amigo' END
                    WHEN p.name_public THEN split_part(trim(p.name), ' ', 1)
                    WHEN f.user_a IS NULL THEN 'Alguien' ELSE upper(left(trim(p.name), 1)) || '.' END,
         s.name, s.days, s.cover_url
  FROM public.routine_shares s
  LEFT JOIN public.friendships f ON f.user_a = least(s.from_user, s.to_user) AND f.user_b = greatest(s.from_user, s.to_user)
  LEFT JOIN public.profiles p ON p.user_id = s.from_user
  WHERE s.to_user = auth.uid() AND NOT s.accepted AND (s.by_link OR f.user_a IS NOT NULL) ORDER BY s.created_at DESC LIMIT 20;
$$;

REVOKE EXECUTE ON FUNCTION public.create_routine_link(text, jsonb, text), public.claim_routine_link(text), public.my_shared_routines() FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.get_routine_link(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_routine_link(text, jsonb, text), public.claim_routine_link(text), public.my_shared_routines() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_routine_link(text) TO anon, authenticated;
