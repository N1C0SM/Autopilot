-- Grupos de amigos con nombre y ranking propio (decisión del dueño, 31-12-2026: «¿no puedo tener como un grupo dentro de Autopilot?»).
-- Se entra solo aceptando la invitación de un amigo tuyo. Dentro se ven los días entrenados desde el lunes: ni kilos, ni ejercicios, ni fechas.
-- Quien no enseña su nombre sale con su @usuario. Lleva el grupo quien más tiempo hace que está en él.

CREATE TABLE IF NOT EXISTS public.friend_groups (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL CHECK (length(name) BETWEEN 1 AND 30),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.friend_group_members (
  group_id uuid NOT NULL REFERENCES public.friend_groups(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  invited_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  joined_at timestamptz,
  declined_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (group_id, user_id)
);
CREATE INDEX IF NOT EXISTS friend_group_members_user_idx ON public.friend_group_members (user_id);
ALTER TABLE public.friend_groups ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.friend_group_members ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.friend_groups, public.friend_group_members FROM anon, authenticated;
GRANT ALL ON public.friend_groups, public.friend_group_members TO service_role;

-- Quién lleva el grupo: el que más tiempo hace que está. Solo para las funciones de aquí.
CREATE OR REPLACE FUNCTION public.friend_group_owner(_group uuid)
RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT m.user_id FROM public.friend_group_members m WHERE m.group_id = _group AND m.joined_at IS NOT NULL ORDER BY m.joined_at, m.user_id LIMIT 1;
$$;

-- Invita a amigos tuyos a un grupo en el que estás. Quien dijo que no, no vuelve a recibirla.
CREATE OR REPLACE FUNCTION public.invite_to_group(p_group uuid, p_friends uuid[])
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me uuid := auth.uid(); v_friend uuid; v_new boolean; v_name text;
BEGIN
  IF v_me IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  SELECT g.name INTO v_name FROM public.friend_groups g JOIN public.friend_group_members m ON m.group_id = g.id
  WHERE g.id = p_group AND m.user_id = v_me AND m.joined_at IS NOT NULL FOR UPDATE OF g;
  IF v_name IS NULL THEN RETURN false; END IF;
  FOREACH v_friend IN ARRAY coalesce(p_friends, '{}') LOOP
    CONTINUE WHEN NOT EXISTS (SELECT 1 FROM public.friendships WHERE user_a = least(v_me, v_friend) AND user_b = greatest(v_me, v_friend));
    IF (SELECT count(*) FROM public.friend_group_members WHERE group_id = p_group AND declined_at IS NULL) >= 30 THEN RETURN false; END IF;
    v_new := NULL;
    INSERT INTO public.friend_group_members (group_id, user_id, invited_by) VALUES (p_group, v_friend, v_me) ON CONFLICT DO NOTHING RETURNING true INTO v_new;
    IF v_new THEN
      INSERT INTO public.notifications (user_id, type, title, message)
      VALUES (v_friend, 'group_invite', '@' || public.my_username() || ' te invita a «' || v_name || '»', 'Acéptalo en tu perfil, en Amigos, y entrenáis en el mismo ranking.');
    END IF;
  END LOOP;
  RETURN true;
END $$;

-- El grupo nuevo, contigo dentro; `NULL` si ya estás en diez.
CREATE OR REPLACE FUNCTION public.create_friend_group(p_name text, p_friends uuid[])
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me uuid := auth.uid(); v_id uuid; v_name text := left(btrim(coalesce(p_name, '')), 30);
BEGIN
  IF v_me IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  IF v_name = '' THEN RAISE EXCEPTION 'invalid_name'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(v_me::text, 3));
  IF (SELECT count(*) FROM public.friend_group_members WHERE user_id = v_me AND joined_at IS NOT NULL) >= 10 THEN RETURN NULL; END IF;
  INSERT INTO public.friend_groups (name) VALUES (v_name) RETURNING id INTO v_id;
  INSERT INTO public.friend_group_members (group_id, user_id, joined_at) VALUES (v_id, v_me, clock_timestamp());
  PERFORM public.invite_to_group(v_id, p_friends);
  RETURN v_id;
END $$;

-- Aceptar o no la invitación. Falso si ya no existe o si ya estás en diez.
CREATE OR REPLACE FUNCTION public.answer_group_invite(p_group uuid, p_accept boolean)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me uuid := auth.uid();
BEGIN
  IF v_me IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(v_me::text, 3));
  IF p_accept AND (SELECT count(*) FROM public.friend_group_members WHERE user_id = v_me AND joined_at IS NOT NULL) >= 10 THEN RETURN false; END IF;
  UPDATE public.friend_group_members SET joined_at = CASE WHEN p_accept THEN clock_timestamp() END, declined_at = CASE WHEN NOT p_accept THEN now() END
  WHERE group_id = p_group AND user_id = v_me AND joined_at IS NULL AND declined_at IS NULL;
  RETURN FOUND;
END $$;

CREATE OR REPLACE FUNCTION public.rename_friend_group(p_group uuid, p_name text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_name text := left(btrim(coalesce(p_name, '')), 30);
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  IF v_name = '' OR public.friend_group_owner(p_group) IS DISTINCT FROM auth.uid() THEN RETURN false; END IF;
  UPDATE public.friend_groups SET name = v_name WHERE id = p_group;
  RETURN FOUND;
END $$;

-- Salir tú o, si llevas el grupo, quitar a alguien. Sin nadie dentro, el grupo desaparece.
CREATE OR REPLACE FUNCTION public.leave_friend_group(p_group uuid, p_user uuid DEFAULT NULL)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me uuid := auth.uid(); v_user uuid := coalesce(p_user, auth.uid()); v_done boolean;
BEGIN
  IF v_me IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  IF v_user <> v_me AND public.friend_group_owner(p_group) IS DISTINCT FROM v_me THEN RETURN false; END IF;
  DELETE FROM public.friend_group_members WHERE group_id = p_group AND user_id = v_user;
  v_done := FOUND;
  DELETE FROM public.friend_groups g WHERE g.id = p_group AND NOT EXISTS (SELECT 1 FROM public.friend_group_members m WHERE m.group_id = g.id AND m.joined_at IS NOT NULL);
  RETURN v_done;
END $$;

-- Mis grupos y las invitaciones que me esperan. De un grupo en el que aún no estoy solo se ve su nombre, cuántos son y quién me invita.
CREATE OR REPLACE FUNCTION public.my_friend_groups(p_today date DEFAULT current_date)
RETURNS TABLE (id uuid, name text, mine boolean, joined boolean, from_name text, size integer, people jsonb, waiting jsonb)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  WITH day AS (
    SELECT least(greatest(p_today, current_date - 1), current_date + 1) AS today
  ), own AS (
    SELECT m.group_id, m.joined_at IS NOT NULL AS joined, m.invited_by, m.created_at
    FROM public.friend_group_members m WHERE m.user_id = auth.uid() AND m.declined_at IS NULL
  ), who AS (
    SELECT m.group_id, m.user_id, m.joined_at IS NOT NULL AS joined, m.user_id = auth.uid() AS is_me,
           CASE WHEN (p.name_public OR m.user_id = auth.uid()) AND coalesce(btrim(p.name), '') <> '' THEN split_part(btrim(p.name), ' ', 1)
                ELSE coalesce('@' || u.username, 'Alguien') END AS name,
           CASE WHEN p.avatar_public OR m.user_id = auth.uid() OR coalesce(p.avatar_url, '') ~ '[?&]m=(autopilot|pantera|tortuga|duo)$' THEN p.avatar_url END AS avatar_url,
           (SELECT count(DISTINCT d.completed_at)::integer FROM public.day_completions d, day
            WHERE d.user_id = m.user_id AND d.completed_at >= date_trunc('week', day.today::timestamp)::date AND d.completed_at <= day.today) AS workouts
    FROM public.friend_group_members m
    JOIN own ON own.group_id = m.group_id
    LEFT JOIN public.profiles p ON p.user_id = m.user_id
    LEFT JOIN public.usernames u ON u.user_id = m.user_id
    WHERE m.declined_at IS NULL
  )
  SELECT g.id, g.name, coalesce(public.friend_group_owner(g.id) = auth.uid(), false), own.joined,
         CASE WHEN NOT own.joined THEN (SELECT w.name FROM who w WHERE w.group_id = g.id AND w.user_id = own.invited_by) END,
         (SELECT count(*)::integer FROM who w WHERE w.group_id = g.id AND w.joined),
         CASE WHEN own.joined THEN (SELECT jsonb_agg(jsonb_build_object('user_id', w.user_id, 'name', w.name, 'avatar_url', w.avatar_url, 'workouts', w.workouts, 'is_me', w.is_me)
                                                     ORDER BY w.workouts DESC, w.is_me DESC, w.name) FROM who w WHERE w.group_id = g.id AND w.joined) ELSE '[]'::jsonb END,
         CASE WHEN own.joined THEN coalesce((SELECT jsonb_agg(w.user_id) FROM who w WHERE w.group_id = g.id AND NOT w.joined), '[]'::jsonb) ELSE '[]'::jsonb END
  FROM own JOIN public.friend_groups g ON g.id = own.group_id
  WHERE own.joined OR EXISTS (SELECT 1 FROM who w WHERE w.group_id = g.id AND w.joined)
  ORDER BY own.joined, own.created_at;
$$;

REVOKE EXECUTE ON FUNCTION public.friend_group_owner(uuid) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.invite_to_group(uuid, uuid[]), public.create_friend_group(text, uuid[]), public.answer_group_invite(uuid, boolean),
  public.rename_friend_group(uuid, text), public.leave_friend_group(uuid, uuid), public.my_friend_groups(date) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.invite_to_group(uuid, uuid[]), public.create_friend_group(text, uuid[]), public.answer_group_invite(uuid, boolean),
  public.rename_friend_group(uuid, text), public.leave_friend_group(uuid, uuid), public.my_friend_groups(date) TO authenticated;
