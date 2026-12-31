-- Compartir una rutina con un amigo y no tener dos iguales en la Comunidad (decisión del dueño, 31-12-2026).
-- Solo entre amigos y nunca con los kilos: `clean_routine_days` rehace los días con lo que se puede ver.

CREATE OR REPLACE FUNCTION public.clean_routine_days(_days jsonb, _name text)
RETURNS jsonb LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
  SELECT jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
    'day', left(d->>'day', 20), 'type', 'gimnasio', 'custom', true, 'routine_name', _name,
    'day_title', left(nullif(trim(d->>'day_title'), ''), 60), 'muscle_focus', coalesce(left(d->>'muscle_focus', 200), ''),
    'exercises', (
      SELECT jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
        'exercise_id', left(coalesce(e->>'exercise_id', ''), 100), 'name', left(e->>'name', 120), 'series', e->'series',
        'reps', left(coalesce(e->>'reps', '10'), 20), 'weight', '0', 'rest', left(coalesce(e->>'rest', '90s'), 20),
        'muscle_group', left(e->>'muscle_group', 60), 'image_url', left(e->>'image_url', 600), 'video_url', left(e->>'video_url', 600),
        'tracking_mode', left(e->>'tracking_mode', 40), 'exercise_type', left(e->>'exercise_type', 40),
        'superset', e->'superset', 'set_kinds', e->'set_kinds')) ORDER BY eo)
      FROM jsonb_array_elements(d->'exercises') WITH ORDINALITY AS x(e, eo)))) ORDER BY o)
  FROM jsonb_array_elements(_days) WITH ORDINALITY AS y(d, o);
$$;

-- La huella de una rutina: sus sesiones con sus ejercicios, series y repeticiones. No cuentan el nombre, los días ni los kilos (`routinePrint` en las apps).
CREATE OR REPLACE FUNCTION public.routine_print(_days jsonb)
RETURNS text LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
  SELECT md5(coalesce(string_agg(s.print, '|' ORDER BY s.print), '')) FROM (
    SELECT string_agg(lower(trim(coalesce(x.e->>'name', ''))) || ':' || coalesce(x.e->>'series', '') || ':' || trim(coalesce(x.e->>'reps', '')), ',' ORDER BY x.o) AS print
    FROM jsonb_array_elements(CASE WHEN jsonb_typeof(_days) = 'array' THEN _days ELSE '[]'::jsonb END) WITH ORDINALITY AS y(d, n),
         jsonb_array_elements(CASE WHEN jsonb_typeof(y.d->'exercises') = 'array' THEN y.d->'exercises' ELSE '[]'::jsonb END) WITH ORDINALITY AS x(e, o)
    GROUP BY y.n) s;
$$;
REVOKE EXECUTE ON FUNCTION public.clean_routine_days(jsonb, text), public.routine_print(jsonb) FROM PUBLIC, anon, authenticated;

-- Publica (o pone al día) una rutina tuya, si no hay ya otra igual. Devuelve «public» o «review».
CREATE OR REPLACE FUNCTION public.publish_routine(_source text, _name text, _days jsonb, _cover text DEFAULT NULL)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  _me uuid := auth.uid();
  _author text;
  _direct boolean;
  _clean jsonb;
  _id uuid;
  _twin text;
BEGIN
  IF _me IS NULL THEN RAISE EXCEPTION 'not_authenticated'; END IF;
  _name := left(trim(coalesce(_name, '')), 60);
  IF length(_name) < 2 OR coalesce(trim(_source), '') = '' OR length(_source) > 100 THEN RAISE EXCEPTION 'invalid_routine'; END IF;
  IF jsonb_typeof(_days) IS DISTINCT FROM 'array' OR pg_column_size(_days) > 200000 THEN RAISE EXCEPTION 'invalid_routine'; END IF;
  IF jsonb_array_length(_days) NOT BETWEEN 1 AND 7 THEN RAISE EXCEPTION 'invalid_routine'; END IF;
  IF EXISTS (SELECT 1 FROM jsonb_array_elements(_days) d
             WHERE jsonb_typeof(d->'exercises') IS DISTINCT FROM 'array' OR d->'exercises' = '[]'::jsonb) THEN
    RAISE EXCEPTION 'invalid_routine';
  END IF;

  SELECT left(nullif(trim(p.name), ''), 60) INTO _author FROM public.profiles p WHERE p.user_id = _me LIMIT 1;
  IF _author IS NULL THEN RAISE EXCEPTION 'name_required'; END IF;
  _direct := public.has_role(_me, 'admin'::public.app_role);

  -- Solo una foto de su propia carpeta.
  IF _cover IS NOT NULL AND (_cover !~ '^https://' OR position('/avatars/' || _me::text || '/' IN _cover) = 0) THEN _cover := NULL; END IF;

  _clean := public.clean_routine_days(_days, _name);

  -- Una publicación por rutina, aunque se pulse dos veces.
  PERFORM pg_advisory_xact_lock(hashtextextended(_me::text, 0));
  SELECT a.template_id INTO _id FROM public.routine_template_authors a WHERE a.author_id = _me AND a.source_id = _source;
  -- Dos iguales en la Comunidad, no: ni tuyas ni de otra persona.
  SELECT t.name INTO _twin FROM public.routine_templates t
  WHERE (t.is_public OR t.in_review) AND t.id IS DISTINCT FROM _id AND public.routine_print(t.days) = public.routine_print(_clean) LIMIT 1;
  IF FOUND THEN RAISE EXCEPTION 'duplicate_routine:%', _twin; END IF;
  IF _id IS NULL THEN
    IF NOT _direct AND (SELECT count(*) FROM public.routine_template_authors a WHERE a.author_id = _me) >= 10 THEN RAISE EXCEPTION 'too_many'; END IF;
    INSERT INTO public.routine_templates (name, days, cover_url, author_name, is_public, in_review)
    VALUES (_name, _clean, _cover, _author, _direct, NOT _direct) RETURNING id INTO _id;
    INSERT INTO public.routine_template_authors (template_id, author_id, source_id) VALUES (_id, _me, _source);
  ELSE
    UPDATE public.routine_templates SET name = _name, days = _clean, cover_url = _cover, author_name = _author, is_public = _direct, in_review = NOT _direct
    WHERE id = _id;
  END IF;
  RETURN CASE WHEN _direct THEN 'public' ELSE 'review' END;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.publish_routine(text, text, jsonb, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.publish_routine(text, text, jsonb, text) TO authenticated;

-- Lo que un amigo te ha pasado y aún no has guardado ni descartado.
CREATE TABLE IF NOT EXISTS public.routine_shares (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  from_user uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  to_user uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  name text NOT NULL,
  days jsonb NOT NULL,
  cover_url text,
  print text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (from_user, to_user, print)
);
CREATE INDEX IF NOT EXISTS routine_shares_to_idx ON public.routine_shares (to_user, created_at DESC);
ALTER TABLE public.routine_shares ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.routine_shares FROM anon, authenticated;
GRANT ALL ON public.routine_shares TO service_role;

-- Una rutina que os habéis pasado es de los dos: `accepted`, y con qué clave la tiene cada uno.
ALTER TABLE public.routine_shares ADD COLUMN IF NOT EXISTS accepted boolean NOT NULL DEFAULT false;
ALTER TABLE public.routine_shares ADD COLUMN IF NOT EXISTS from_key text;
ALTER TABLE public.routine_shares ADD COLUMN IF NOT EXISTS to_key text;
DROP FUNCTION IF EXISTS public.share_routine(uuid, text, jsonb, text);
CREATE OR REPLACE FUNCTION public.share_routine(_friend uuid, _name text, _days jsonb, _cover text DEFAULT NULL, _source text DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  _me uuid := auth.uid();
  _clean jsonb;
BEGIN
  IF _me IS NULL THEN RAISE EXCEPTION 'not_authenticated'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.friendships f WHERE f.user_a = least(_me, _friend) AND f.user_b = greatest(_me, _friend)) THEN RAISE EXCEPTION 'not_friends'; END IF;
  _name := left(coalesce(nullif(trim(_name), ''), 'Rutina'), 60);
  IF jsonb_typeof(_days) IS DISTINCT FROM 'array' OR pg_column_size(_days) > 200000 THEN RAISE EXCEPTION 'invalid_routine'; END IF;
  IF jsonb_array_length(_days) NOT BETWEEN 1 AND 7 OR EXISTS (SELECT 1 FROM jsonb_array_elements(_days) d
     WHERE jsonb_typeof(d->'exercises') IS DISTINCT FROM 'array' OR d->'exercises' = '[]'::jsonb) THEN RAISE EXCEPTION 'invalid_routine'; END IF;
  IF _cover IS NOT NULL AND (_cover !~ '^https://' OR position('/avatars/' || _me::text || '/' IN _cover) = 0) THEN _cover := NULL; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(_me::text, 1));
  IF (SELECT count(*) FROM public.routine_shares s WHERE s.from_user = _me AND s.to_user = _friend AND NOT s.accepted) >= 20 THEN RAISE EXCEPTION 'too_many'; END IF;
  _clean := public.clean_routine_days(_days, _name);
  INSERT INTO public.routine_shares (from_user, to_user, name, days, cover_url, print, from_key)
  VALUES (_me, _friend, _name, _clean, _cover, public.routine_print(_clean), left(nullif(trim(_source), ''), 100))
  ON CONFLICT (from_user, to_user, print) DO UPDATE SET name = excluded.name, days = excluded.days, cover_url = excluded.cover_url, from_key = coalesce(excluded.from_key, routine_shares.from_key), created_at = now();
END;
$$;

-- Lo que te han pasado, con quién fue (el nombre, como en `get_friends`). Si dejáis de ser amigos, deja de verse.
CREATE OR REPLACE FUNCTION public.my_shared_routines()
RETURNS TABLE (id uuid, from_name text, name text, days jsonb, cover_url text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT s.id, CASE WHEN coalesce(trim(p.name), '') = '' THEN 'Un amigo' WHEN p.name_public THEN split_part(trim(p.name), ' ', 1) ELSE upper(left(trim(p.name), 1)) || '.' END,
         s.name, s.days, s.cover_url
  FROM public.routine_shares s
  JOIN public.friendships f ON f.user_a = least(s.from_user, s.to_user) AND f.user_b = greatest(s.from_user, s.to_user)
  LEFT JOIN public.profiles p ON p.user_id = s.from_user
  WHERE s.to_user = auth.uid() AND NOT s.accepted ORDER BY s.created_at DESC LIMIT 20;
$$;

-- «Ahora no»: desaparece.
CREATE OR REPLACE FUNCTION public.dismiss_shared_routine(_id uuid)
RETURNS void LANGUAGE sql SECURITY DEFINER SET search_path = '' AS $$
  DELETE FROM public.routine_shares WHERE id = _id AND to_user = auth.uid() AND NOT accepted;
$$;
-- «Guardar»: desde ahora es de los dos. `_key`, la clave con la que queda en tus rutinas.
CREATE OR REPLACE FUNCTION public.accept_shared_routine(_id uuid, _key text)
RETURNS void LANGUAGE sql SECURITY DEFINER SET search_path = '' AS $$
  UPDATE public.routine_shares SET accepted = true, to_key = left(_key, 100) WHERE id = _id AND to_user = auth.uid();
$$;

-- Con quién tienes cada rutina («Con Diego») y a quién se la has pasado sin respuesta aún.
CREATE OR REPLACE FUNCTION public.my_routine_friends()
RETURNS TABLE (routine_key text, friend_id uuid, friend_name text, accepted boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT m.key, m.friend, CASE WHEN coalesce(trim(p.name), '') = '' THEN 'un amigo' WHEN p.name_public THEN split_part(trim(p.name), ' ', 1) ELSE upper(left(trim(p.name), 1)) || '.' END, bool_or(m.accepted)
  FROM (SELECT s.from_key AS key, s.to_user AS friend, s.accepted FROM public.routine_shares s WHERE s.from_user = auth.uid()
        UNION ALL
        SELECT s.to_key, s.from_user, true FROM public.routine_shares s WHERE s.to_user = auth.uid() AND s.accepted) m
  JOIN public.friendships f ON f.user_a = least(auth.uid(), m.friend) AND f.user_b = greatest(auth.uid(), m.friend)
  LEFT JOIN public.profiles p ON p.user_id = m.friend
  WHERE m.key IS NOT NULL GROUP BY 1, 2, 3 ORDER BY 3;
$$;

-- Al borrar tu rutina deja de ser de los dos, y se podrá volver a pasar.
CREATE OR REPLACE FUNCTION public.leave_shared_routine(_key text)
RETURNS void LANGUAGE sql SECURITY DEFINER SET search_path = '' AS $$
  DELETE FROM public.routine_shares WHERE accepted AND ((from_user = auth.uid() AND from_key = _key) OR (to_user = auth.uid() AND to_key = _key));
$$;
REVOKE EXECUTE ON FUNCTION public.share_routine(uuid, text, jsonb, text, text), public.my_shared_routines(), public.dismiss_shared_routine(uuid), public.accept_shared_routine(uuid, text), public.my_routine_friends(), public.leave_shared_routine(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.share_routine(uuid, text, jsonb, text, text), public.my_shared_routines(), public.dismiss_shared_routine(uuid), public.accept_shared_routine(uuid, text), public.my_routine_friends(), public.leave_shared_routine(text) TO authenticated;
