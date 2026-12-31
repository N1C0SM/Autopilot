-- Lo que un amigo puede ver de ti en tu ficha: tus medallas y tus rutinas (decisión del dueño, 31-12-2026). Las dos apagadas hasta que
-- tú las enciendes en Privacidad. Solo entre amigos; las rutinas, sin los kilos.
CREATE TABLE IF NOT EXISTS public.friend_showcase (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  medals jsonb NOT NULL DEFAULT '[]'::jsonb,
  medals_public boolean NOT NULL DEFAULT false,
  routines_public boolean NOT NULL DEFAULT false
);
ALTER TABLE public.friend_showcase ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.friend_showcase FROM anon, authenticated;
GRANT ALL ON public.friend_showcase TO service_role;

CREATE OR REPLACE FUNCTION public.my_showcase()
RETURNS TABLE (medals_public boolean, routines_public boolean) LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT coalesce(s.medals_public, false), coalesce(s.routines_public, false) FROM (SELECT auth.uid() AS id) me LEFT JOIN public.friend_showcase s ON s.user_id = me.id WHERE me.id IS NOT NULL;
$$;

CREATE OR REPLACE FUNCTION public.set_my_showcase(p_medals boolean, p_routines boolean)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  INSERT INTO public.friend_showcase (user_id, medals_public, routines_public) VALUES (auth.uid(), coalesce(p_medals, false), coalesce(p_routines, false))
  ON CONFLICT (user_id) DO UPDATE SET medals_public = excluded.medals_public, routines_public = excluded.routines_public;
END $$;

-- Los logros que ya tienes: se suman a los de antes, porque una medalla ganada no se pierde.
CREATE OR REPLACE FUNCTION public.set_my_medals(p_ids jsonb)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me uuid := auth.uid(); v_ids jsonb;
BEGIN
  IF v_me IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  IF jsonb_typeof(p_ids) IS DISTINCT FROM 'array' OR pg_column_size(p_ids) > 4000 THEN RAISE EXCEPTION 'invalid medals'; END IF;
  SELECT coalesce(jsonb_agg(x.id ORDER BY x.id), '[]'::jsonb) INTO v_ids FROM (
    SELECT DISTINCT e.id FROM (
      SELECT jsonb_array_elements_text(p_ids) AS id
      UNION ALL SELECT jsonb_array_elements_text(s.medals) FROM public.friend_showcase s WHERE s.user_id = v_me) e
    WHERE e.id ~ '^[a-z0-9_]{1,32}$' ORDER BY e.id LIMIT 60) x;
  INSERT INTO public.friend_showcase (user_id, medals) VALUES (v_me, v_ids) ON CONFLICT (user_id) DO UPDATE SET medals = excluded.medals;
END $$;

-- Las rutinas de alguien, sin kilos: las suyas y, si no tiene ninguna guardada, la de su semana.
CREATE OR REPLACE FUNCTION public.showcase_routines(_user uuid)
RETURNS TABLE (key text, name text, cover_url text, days jsonb) LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  WITH plan AS (
    SELECT CASE WHEN jsonb_typeof(p.routines_json) = 'array' THEN p.routines_json ELSE '[]'::jsonb END AS own,
           CASE WHEN jsonb_typeof(p.workouts_json) = 'array' THEN p.workouts_json ELSE '[]'::jsonb END AS week
    FROM public.training_plan p WHERE p.user_id = _user LIMIT 1
  ), sessions AS (
    SELECT coalesce(nullif(trim(x.d->>'routine_id'), ''), nullif(trim(x.d->>'routine_name'), ''), 'Mi rutina') AS key,
           coalesce(nullif(trim(x.d->>'routine_name'), ''), 'Mi rutina') AS name, x.d, x.n FROM plan, jsonb_array_elements(plan.own) WITH ORDINALITY AS x(d, n)
    UNION ALL
    SELECT 'semana', 'Su semana', x.d, x.n FROM plan, jsonb_array_elements(plan.week) WITH ORDINALITY AS x(d, n) WHERE plan.own = '[]'::jsonb
  ), whole AS (
    SELECT s.key, left(min(s.name), 60) AS name, min(s.n) AS n, jsonb_agg(s.d ORDER BY s.n) AS days,
           min(s.d->>'cover_url') FILTER (WHERE s.d->>'cover_url' ~ '^https://') AS cover
    FROM sessions s WHERE jsonb_typeof(s.d->'exercises') = 'array' AND s.d->'exercises' <> '[]'::jsonb GROUP BY s.key HAVING count(*) <= 7
  )
  SELECT w.key, w.name, w.cover, public.clean_routine_days(w.days, w.name) FROM whole w ORDER BY w.n LIMIT 20;
$$;

-- La ficha de un amigo: `null` en lo que no enseña; nada si no lo sois.
CREATE OR REPLACE FUNCTION public.get_friend_showcase(p_friend uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT jsonb_build_object(
    'medals', (SELECT s.medals FROM public.friend_showcase s WHERE s.user_id = p_friend AND s.medals_public),
    'routines', (SELECT coalesce((SELECT jsonb_agg(jsonb_build_object('key', r.key, 'name', r.name, 'cover_url', r.cover_url, 'days', r.days)) FROM public.showcase_routines(p_friend) r), '[]'::jsonb)
                 FROM public.friend_showcase s WHERE s.user_id = p_friend AND s.routines_public))
  WHERE EXISTS (SELECT 1 FROM public.friendships f WHERE f.user_a = least(auth.uid(), p_friend) AND f.user_b = greatest(auth.uid(), p_friend));
$$;

-- Quedarte con una rutina que enseña un amigo: te espera en Entreno, igual que si te la pasara. «added», «have» o «missing».
CREATE OR REPLACE FUNCTION public.claim_friend_routine(p_friend uuid, p_key text)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me uuid := auth.uid(); v_print text; r record;
BEGIN
  IF v_me IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.friendships f WHERE f.user_a = least(v_me, p_friend) AND f.user_b = greatest(v_me, p_friend))
     OR NOT EXISTS (SELECT 1 FROM public.friend_showcase s WHERE s.user_id = p_friend AND s.routines_public) THEN RETURN 'missing'; END IF;
  SELECT * INTO r FROM public.showcase_routines(p_friend) x WHERE x.key = p_key;
  IF NOT FOUND THEN RETURN 'missing'; END IF;
  v_print := public.routine_print(r.days);
  IF EXISTS (SELECT 1 FROM public.routine_shares s WHERE s.from_user = p_friend AND s.to_user = v_me AND s.print = v_print AND s.accepted) THEN RETURN 'have'; END IF;
  INSERT INTO public.routine_shares (from_user, to_user, name, days, cover_url, print, by_link)
  VALUES (p_friend, v_me, r.name, r.days, r.cover_url, v_print, true)
  ON CONFLICT (from_user, to_user, print) DO UPDATE SET by_link = true, created_at = now();
  RETURN 'added';
END $$;

REVOKE EXECUTE ON FUNCTION public.showcase_routines(uuid) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.my_showcase(), public.set_my_showcase(boolean, boolean), public.set_my_medals(jsonb), public.get_friend_showcase(uuid), public.claim_friend_routine(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.my_showcase(), public.set_my_showcase(boolean, boolean), public.set_my_medals(jsonb), public.get_friend_showcase(uuid), public.claim_friend_routine(uuid, text) TO authenticated;
