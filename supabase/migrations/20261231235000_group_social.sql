-- 31-12-2026. 1) El nivel por músculo se perdía si la cuenta no tenía fila en `friend_codes` (las que entran ya con nombre de usuario).
-- 2) Añadir a amigos a alguien de tu grupo. 3) Pasar una rutina a todo el grupo.
CREATE OR REPLACE FUNCTION public.set_my_muscle_levels(p_levels jsonb)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_clean jsonb;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  IF jsonb_typeof(p_levels) IS DISTINCT FROM 'object' OR pg_column_size(p_levels) > 4000 THEN RAISE EXCEPTION 'invalid levels'; END IF;
  -- Solo nombres cortos con un nivel de 0 a 4; lo demás se descarta.
  SELECT coalesce(jsonb_object_agg(l.key, l.value), '{}'::jsonb) INTO v_clean
  FROM (SELECT e.key, e.value FROM jsonb_each(p_levels) e
        WHERE length(e.key) <= 24 AND jsonb_typeof(e.value) = 'number' AND e.value::text IN ('0', '1', '2', '3', '4') LIMIT 30) l;
  PERFORM public.get_friend_code();
  UPDATE public.friend_codes SET muscle_levels = v_clean WHERE user_id = auth.uid();
END $$;

-- Quitar a alguien cambia tu código, pero no borra tu nivel.
CREATE OR REPLACE FUNCTION public.remove_friend(p_friend uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  DELETE FROM public.friendships
  WHERE user_a = least(auth.uid(), p_friend) AND user_b = greatest(auth.uid(), p_friend);
  IF FOUND THEN UPDATE public.friend_codes SET code = upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 10)) WHERE user_id = auth.uid(); END IF;
END $$;

-- Se lo pide como con su nombre de usuario, sin saberlo: basta con estar los dos dentro del grupo.
CREATE OR REPLACE FUNCTION public.request_group_friend(p_group uuid, p_user uuid)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  IF (SELECT count(*) FROM public.friend_group_members m WHERE m.group_id = p_group AND m.joined_at IS NOT NULL AND m.user_id IN (auth.uid(), p_user)) < 2 THEN RETURN 'missing'; END IF;
  RETURN public.request_friend((SELECT u.username FROM public.usernames u WHERE u.user_id = p_user));
END $$;

-- Le sale a cada uno en Entreno, sin los kilos, también a quien no es amigo tuyo (`by_link`: no hace falta serlo). Devuelve a cuántos.
CREATE OR REPLACE FUNCTION public.share_routine_with_group(_group uuid, _name text, _days jsonb, _cover text DEFAULT NULL, _source text DEFAULT NULL)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE _me uuid := auth.uid(); _clean jsonb; _sent integer;
BEGIN
  IF _me IS NULL THEN RAISE EXCEPTION 'not_authenticated'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.friend_group_members m WHERE m.group_id = _group AND m.user_id = _me AND m.joined_at IS NOT NULL) THEN RAISE EXCEPTION 'not_in_group'; END IF;
  _name := left(coalesce(nullif(trim(_name), ''), 'Rutina'), 60);
  IF jsonb_typeof(_days) IS DISTINCT FROM 'array' OR pg_column_size(_days) > 200000 THEN RAISE EXCEPTION 'invalid_routine'; END IF;
  IF jsonb_array_length(_days) NOT BETWEEN 1 AND 7 OR EXISTS (SELECT 1 FROM jsonb_array_elements(_days) d
     WHERE jsonb_typeof(d->'exercises') IS DISTINCT FROM 'array' OR d->'exercises' = '[]'::jsonb) THEN RAISE EXCEPTION 'invalid_routine'; END IF;
  IF _cover IS NOT NULL AND (_cover !~ '^https://' OR position('/avatars/' || _me::text || '/' IN _cover) = 0) THEN _cover := NULL; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(_me::text, 1));
  _clean := public.clean_routine_days(_days, _name);
  INSERT INTO public.routine_shares (from_user, to_user, name, days, cover_url, print, from_key, by_link)
  SELECT _me, m.user_id, _name, _clean, _cover, public.routine_print(_clean), left(nullif(trim(_source), ''), 100), true
  FROM public.friend_group_members m
  WHERE m.group_id = _group AND m.joined_at IS NOT NULL AND m.user_id <> _me
    AND (SELECT count(*) FROM public.routine_shares s WHERE s.from_user = _me AND s.to_user = m.user_id AND NOT s.accepted) < 20
  ON CONFLICT (from_user, to_user, print) DO UPDATE SET name = excluded.name, days = excluded.days, cover_url = excluded.cover_url, from_key = coalesce(excluded.from_key, routine_shares.from_key), by_link = true, created_at = now();
  GET DIAGNOSTICS _sent = ROW_COUNT;
  RETURN _sent;
END $$;

REVOKE EXECUTE ON FUNCTION public.set_my_muscle_levels(jsonb), public.remove_friend(uuid), public.request_group_friend(uuid, uuid), public.share_routine_with_group(uuid, text, jsonb, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_my_muscle_levels(jsonb), public.remove_friend(uuid), public.request_group_friend(uuid, uuid), public.share_routine_with_group(uuid, text, jsonb, text, text) TO authenticated;
