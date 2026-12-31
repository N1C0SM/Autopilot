-- Amigos por nombre de usuario (decisión del dueño, 31-12-2026): se busca a alguien por su @nombre y él acepta.
-- El enlace de invitar sigue añadiendo directamente: lleva el código de `friend_codes`, que ya no se enseña en ningún sitio.
CREATE TABLE IF NOT EXISTS public.usernames (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  username text NOT NULL UNIQUE CHECK (username ~ '^[a-z0-9](?:[a-z0-9_.]{1,18})[a-z0-9]$')
);
CREATE TABLE IF NOT EXISTS public.friend_requests (
  from_user uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  to_user uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  declined_at timestamptz,
  PRIMARY KEY (from_user, to_user),
  CHECK (from_user <> to_user)
);
CREATE INDEX IF NOT EXISTS friend_requests_to_idx ON public.friend_requests (to_user);
ALTER TABLE public.usernames ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.friend_requests ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.usernames, public.friend_requests FROM anon, authenticated;

-- El mío; la primera vez sale de mi nombre («Nicolás San» → nicolas, nicolas2…).
CREATE OR REPLACE FUNCTION public.my_username()
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me uuid := auth.uid(); v_name text; v_base text; v_try text; v_n integer := 1;
BEGIN
  IF v_me IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  SELECT username INTO v_name FROM public.usernames WHERE user_id = v_me;
  IF v_name IS NOT NULL THEN RETURN v_name; END IF;
  SELECT left(regexp_replace(translate(lower(split_part(btrim(coalesce(p.name, '')), ' ', 1)), 'áàäâéèëêíìïîóòöôúùüûñç', 'aaaaeeeeiiiioooouuuunc'), '[^a-z0-9]', '', 'g'), 14)
  INTO v_base FROM public.profiles p WHERE p.user_id = v_me;
  IF coalesce(length(v_base), 0) < 3 OR v_base IN ('autopilot', 'admin', 'soporte', 'ayuda') THEN v_base := 'atleta'; END IF;
  v_try := v_base;
  LOOP
    BEGIN
      INSERT INTO public.usernames (user_id, username) VALUES (v_me, v_try) ON CONFLICT (user_id) DO NOTHING;
      EXIT;
    EXCEPTION WHEN unique_violation THEN
      v_n := v_n + 1;
      v_try := v_base || CASE WHEN v_n <= 50 THEN v_n::text ELSE substr(replace(gen_random_uuid()::text, '-', ''), 1, 5) END;
    END;
  END LOOP;
  SELECT username INTO v_name FROM public.usernames WHERE user_id = v_me;
  RETURN v_name;
END $$;

-- 'ok', 'taken' o 'invalid'.
CREATE OR REPLACE FUNCTION public.set_username(p_username text)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_name text := lower(btrim(coalesce(p_username, '')));
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  IF v_name !~ '^[a-z0-9](?:[a-z0-9_.]{1,18})[a-z0-9]$' THEN RETURN 'invalid'; END IF;
  IF v_name IN ('autopilot', 'admin', 'soporte', 'ayuda') AND NOT public.has_role(auth.uid(), 'admin'::public.app_role) THEN RETURN 'taken'; END IF;
  INSERT INTO public.usernames (user_id, username) VALUES (auth.uid(), v_name)
  ON CONFLICT (user_id) DO UPDATE SET username = excluded.username;
  RETURN 'ok';
EXCEPTION WHEN unique_violation THEN RETURN 'taken';
END $$;

-- 'sent', 'added' (ya te lo había pedido), 'friends', 'self', 'missing' o 'limit'. A quien rechazó no se le vuelve a avisar.
CREATE OR REPLACE FUNCTION public.request_friend(p_username text)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me uuid := auth.uid(); v_friend uuid; v_new boolean;
BEGIN
  IF v_me IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  SELECT user_id INTO v_friend FROM public.usernames WHERE username = lower(btrim(coalesce(p_username, '')));
  IF v_friend IS NULL THEN RETURN 'missing'; END IF;
  IF v_friend = v_me THEN RETURN 'self'; END IF;
  IF EXISTS (SELECT 1 FROM public.friendships WHERE user_a = least(v_me, v_friend) AND user_b = greatest(v_me, v_friend)) THEN RETURN 'friends'; END IF;
  IF (SELECT count(*) FROM public.friendships WHERE v_me IN (user_a, user_b)) >= 50 THEN RETURN 'limit'; END IF;
  IF EXISTS (SELECT 1 FROM public.friend_requests WHERE from_user = v_friend AND to_user = v_me) THEN
    RETURN CASE WHEN public.answer_friend_request(v_friend, true) THEN 'added' ELSE 'limit' END;
  END IF;
  IF (SELECT count(*) FROM public.friend_requests WHERE from_user = v_me AND created_at > now() - interval '1 day') >= 20 THEN RETURN 'limit'; END IF;
  INSERT INTO public.friend_requests (from_user, to_user) VALUES (v_me, v_friend) ON CONFLICT DO NOTHING RETURNING true INTO v_new;
  IF v_new THEN
    INSERT INTO public.notifications (user_id, type, title, message)
    VALUES (v_friend, 'friend_request', '@' || public.my_username() || ' quiere entrenar contigo', 'Acéptalo en tu perfil, en Amigos.');
  END IF;
  RETURN 'sent';
END $$;

-- Quién me lo ha pedido. El nombre y la foto, solo si los enseña.
CREATE OR REPLACE FUNCTION public.my_friend_requests()
RETURNS TABLE (user_id uuid, username text, name text, avatar_url text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT r.from_user, u.username, CASE WHEN p.name_public THEN nullif(btrim(p.name), '') END, CASE WHEN p.avatar_public THEN p.avatar_url END
  FROM public.friend_requests r
  JOIN public.usernames u ON u.user_id = r.from_user
  LEFT JOIN public.profiles p ON p.user_id = r.from_user
  WHERE r.to_user = auth.uid() AND r.declined_at IS NULL
  ORDER BY r.created_at DESC LIMIT 50;
$$;

CREATE OR REPLACE FUNCTION public.answer_friend_request(p_from uuid, p_accept boolean)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me uuid := auth.uid();
BEGIN
  IF v_me IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.friend_requests WHERE from_user = p_from AND to_user = v_me) THEN RETURN false; END IF;
  IF NOT p_accept THEN
    UPDATE public.friend_requests SET declined_at = now() WHERE from_user = p_from AND to_user = v_me;
    RETURN true;
  END IF;
  IF (SELECT count(*) FROM public.friendships WHERE v_me IN (user_a, user_b)) >= 50
     OR (SELECT count(*) FROM public.friendships WHERE p_from IN (user_a, user_b)) >= 50 THEN RETURN false; END IF;
  INSERT INTO public.friendships (user_a, user_b) VALUES (least(v_me, p_from), greatest(v_me, p_from)) ON CONFLICT DO NOTHING;
  DELETE FROM public.friend_requests WHERE (from_user = p_from AND to_user = v_me) OR (from_user = v_me AND to_user = p_from);
  INSERT INTO public.notifications (user_id, type, title, message)
  VALUES (p_from, 'friend_accepted', '@' || public.my_username() || ' ya entrena contigo', 'Mira en Amigos quién entrena más esta semana.');
  RETURN true;
END $$;

REVOKE EXECUTE ON FUNCTION public.my_username(), public.set_username(text), public.request_friend(text), public.my_friend_requests(), public.answer_friend_request(uuid, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.my_username(), public.set_username(text), public.request_friend(text), public.my_friend_requests(), public.answer_friend_request(uuid, boolean) TO authenticated;
