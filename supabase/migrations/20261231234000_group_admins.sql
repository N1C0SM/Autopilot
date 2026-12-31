-- Grupos como los de WhatsApp (decisión del dueño, 31-12-2026): foto, nombre, descripción y administradores. Solo ellos editan el grupo,
-- añaden y sacan gente y nombran a otros. Lo es quien lo crea, y a esa persona nadie la saca ni le quita el cargo. Un grupo nunca se queda
-- sin administrador: si se va el último, pasa a quien más tiempo lleva.
ALTER TABLE public.friend_groups
  ADD COLUMN IF NOT EXISTS description text NOT NULL DEFAULT '' CHECK (length(description) <= 200),
  ADD COLUMN IF NOT EXISTS photo_url text,
  ADD COLUMN IF NOT EXISTS created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.friend_group_members ADD COLUMN IF NOT EXISTS is_admin boolean NOT NULL DEFAULT false;

-- Los grupos que ya había: lo administra quien los llevaba.
UPDATE public.friend_groups g SET created_by = public.friend_group_owner(g.id) WHERE g.created_by IS NULL;
UPDATE public.friend_group_members m SET is_admin = true FROM public.friend_groups g WHERE g.id = m.group_id AND g.created_by = m.user_id;

DROP FUNCTION IF EXISTS public.my_friend_groups(date);
DROP FUNCTION IF EXISTS public.rename_friend_group(uuid, text);
DROP FUNCTION IF EXISTS public.create_friend_group(text, uuid[]);
DROP FUNCTION IF EXISTS public.friend_group_owner(uuid);

-- Solo para las funciones de aquí.
CREATE OR REPLACE FUNCTION public.is_group_admin(_group uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (SELECT 1 FROM public.friend_group_members m WHERE m.group_id = _group AND m.user_id = auth.uid() AND m.joined_at IS NOT NULL AND m.is_admin);
$$;
-- La foto sale siempre de la carpeta de quien la sube: nunca una dirección de fuera.
CREATE OR REPLACE FUNCTION public.own_group_photo(_url text)
RETURNS text LANGUAGE sql STABLE SET search_path = '' AS $$
  SELECT CASE WHEN length(_url) <= 400 AND _url ~ ('^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/avatars/' || auth.uid()::text || '/[A-Za-z0-9._-]+$') THEN _url END;
$$;

-- Al irse alguien (o borrar su cuenta): sin nadie dentro, el grupo desaparece; sin administradores, pasa a quien más tiempo lleva.
CREATE OR REPLACE FUNCTION public.keep_group_admin()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.friend_group_members m WHERE m.group_id = OLD.group_id AND m.joined_at IS NOT NULL) THEN
    DELETE FROM public.friend_groups g WHERE g.id = OLD.group_id;
  ELSIF NOT EXISTS (SELECT 1 FROM public.friend_group_members m WHERE m.group_id = OLD.group_id AND m.joined_at IS NOT NULL AND m.is_admin) THEN
    UPDATE public.friend_group_members SET is_admin = true WHERE group_id = OLD.group_id AND user_id = (
      SELECT m.user_id FROM public.friend_group_members m WHERE m.group_id = OLD.group_id AND m.joined_at IS NOT NULL ORDER BY m.joined_at, m.user_id LIMIT 1);
  END IF;
  UPDATE public.friend_groups g SET created_by = NULL WHERE g.id = OLD.group_id AND g.created_by = OLD.user_id;
  RETURN NULL;
END $$;
DROP TRIGGER IF EXISTS keep_group_admin ON public.friend_group_members;
CREATE TRIGGER keep_group_admin AFTER DELETE ON public.friend_group_members FOR EACH ROW EXECUTE FUNCTION public.keep_group_admin();

-- Un administrador invita a amigos suyos. Quien dijo que no, no vuelve a recibirla.
CREATE OR REPLACE FUNCTION public.invite_to_group(p_group uuid, p_friends uuid[])
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me uuid := auth.uid(); v_friend uuid; v_new boolean; v_name text;
BEGIN
  IF v_me IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  SELECT g.name INTO v_name FROM public.friend_groups g WHERE g.id = p_group FOR UPDATE;
  IF v_name IS NULL OR NOT public.is_group_admin(p_group) THEN RETURN false; END IF;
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

-- El grupo nuevo, contigo dentro y de administrador; `NULL` si ya estás en diez.
CREATE OR REPLACE FUNCTION public.create_friend_group(p_name text, p_friends uuid[], p_description text DEFAULT '', p_photo text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me uuid := auth.uid(); v_id uuid; v_name text := btrim(left(btrim(coalesce(p_name, '')), 30));
BEGIN
  IF v_me IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  IF v_name = '' THEN RAISE EXCEPTION 'invalid_name'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(v_me::text, 3));
  IF (SELECT count(*) FROM public.friend_group_members WHERE user_id = v_me AND joined_at IS NOT NULL) >= 10 THEN RETURN NULL; END IF;
  INSERT INTO public.friend_groups (name, description, photo_url, created_by)
  VALUES (v_name, left(btrim(coalesce(p_description, '')), 200), public.own_group_photo(p_photo), v_me) RETURNING id INTO v_id;
  INSERT INTO public.friend_group_members (group_id, user_id, joined_at, is_admin) VALUES (v_id, v_me, clock_timestamp(), true);
  PERFORM public.invite_to_group(v_id, p_friends);
  RETURN v_id;
END $$;

-- Nombre, descripción y foto. `p_photo` vacío la quita; `NULL` la deja como está.
CREATE OR REPLACE FUNCTION public.update_friend_group(p_group uuid, p_name text, p_description text, p_photo text DEFAULT NULL)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_name text := btrim(left(btrim(coalesce(p_name, '')), 30)); v_photo text := public.own_group_photo(p_photo);
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  IF v_name = '' OR NOT public.is_group_admin(p_group) OR (coalesce(p_photo, '') <> '' AND v_photo IS NULL) THEN RETURN false; END IF;
  UPDATE public.friend_groups SET name = v_name, description = left(btrim(coalesce(p_description, '')), 200),
    photo_url = CASE WHEN p_photo IS NULL THEN photo_url ELSE v_photo END WHERE id = p_group;
  RETURN FOUND;
END $$;

-- Nombrar o quitar administradores. A quien creó el grupo solo puede quitárselo él, y siempre queda al menos uno.
CREATE OR REPLACE FUNCTION public.set_group_admin(p_group uuid, p_user uuid, p_admin boolean)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me uuid := auth.uid(); v_name text; v_creator uuid; v_done boolean;
BEGIN
  IF v_me IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  SELECT g.name, g.created_by INTO v_name, v_creator FROM public.friend_groups g WHERE g.id = p_group FOR UPDATE;
  IF p_admin IS NULL OR NOT public.is_group_admin(p_group) THEN RETURN false; END IF;
  IF NOT p_admin AND ((p_user = v_creator AND p_user <> v_me)
    OR NOT EXISTS (SELECT 1 FROM public.friend_group_members m WHERE m.group_id = p_group AND m.joined_at IS NOT NULL AND m.is_admin AND m.user_id <> p_user)) THEN RETURN false; END IF;
  UPDATE public.friend_group_members SET is_admin = p_admin WHERE group_id = p_group AND user_id = p_user AND joined_at IS NOT NULL AND is_admin <> p_admin;
  v_done := FOUND;
  IF v_done AND p_admin THEN
    INSERT INTO public.notifications (user_id, type, title, message)
    VALUES (p_user, 'group_admin', 'Ya administras «' || v_name || '»', 'Puedes añadir y sacar gente, y cambiar la foto, el nombre y la descripción.');
  END IF;
  RETURN v_done;
END $$;

-- Salir tú o, si administras el grupo, sacar a alguien (menos a quien lo creó).
CREATE OR REPLACE FUNCTION public.leave_friend_group(p_group uuid, p_user uuid DEFAULT NULL)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me uuid := auth.uid(); v_user uuid := coalesce(p_user, auth.uid()); v_creator uuid;
BEGIN
  IF v_me IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  SELECT g.created_by INTO v_creator FROM public.friend_groups g WHERE g.id = p_group FOR UPDATE;
  IF v_user <> v_me AND (v_user = v_creator OR NOT public.is_group_admin(p_group)) THEN RETURN false; END IF;
  DELETE FROM public.friend_group_members WHERE group_id = p_group AND user_id = v_user;
  RETURN FOUND;
END $$;

-- Mis grupos y las invitaciones que me esperan. De un grupo en el que aún no estoy solo se ve su cara, cuántos son y quién me invita.
CREATE OR REPLACE FUNCTION public.my_friend_groups(p_today date DEFAULT current_date)
RETURNS TABLE (id uuid, name text, mine boolean, joined boolean, from_name text, size integer, people jsonb, waiting jsonb, description text, photo_url text, pending jsonb)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  WITH day AS (
    SELECT least(greatest(p_today, current_date - 1), current_date + 1) AS today
  ), own AS (
    SELECT m.group_id, m.joined_at IS NOT NULL AS joined, m.invited_by, m.created_at
    FROM public.friend_group_members m WHERE m.user_id = auth.uid() AND m.declined_at IS NULL
  ), who AS (
    SELECT m.group_id, m.user_id, m.joined_at IS NOT NULL AS joined, m.user_id = auth.uid() AS is_me, m.is_admin,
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
  SELECT g.id, g.name, public.is_group_admin(g.id), own.joined,
         CASE WHEN NOT own.joined THEN (SELECT w.name FROM who w WHERE w.group_id = g.id AND w.user_id = own.invited_by) END,
         (SELECT count(*)::integer FROM who w WHERE w.group_id = g.id AND w.joined),
         CASE WHEN own.joined THEN (SELECT jsonb_agg(jsonb_build_object('user_id', w.user_id, 'name', w.name, 'avatar_url', w.avatar_url, 'workouts', w.workouts, 'is_me', w.is_me,
                                                       'is_admin', w.is_admin, 'is_creator', w.user_id IS NOT DISTINCT FROM g.created_by)
                                                     ORDER BY w.workouts DESC, w.is_me DESC, w.name) FROM who w WHERE w.group_id = g.id AND w.joined) ELSE '[]'::jsonb END,
         CASE WHEN own.joined THEN coalesce((SELECT jsonb_agg(w.user_id) FROM who w WHERE w.group_id = g.id AND NOT w.joined), '[]'::jsonb) ELSE '[]'::jsonb END,
         g.description, g.photo_url,
         CASE WHEN own.joined THEN coalesce((SELECT jsonb_agg(jsonb_build_object('user_id', w.user_id, 'name', w.name, 'avatar_url', w.avatar_url) ORDER BY w.name)
                                             FROM who w WHERE w.group_id = g.id AND NOT w.joined), '[]'::jsonb) ELSE '[]'::jsonb END
  FROM own JOIN public.friend_groups g ON g.id = own.group_id
  WHERE own.joined OR EXISTS (SELECT 1 FROM who w WHERE w.group_id = g.id AND w.joined)
  ORDER BY own.joined, own.created_at;
$$;

REVOKE EXECUTE ON FUNCTION public.is_group_admin(uuid), public.own_group_photo(text), public.keep_group_admin() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.invite_to_group(uuid, uuid[]), public.create_friend_group(text, uuid[], text, text), public.update_friend_group(uuid, text, text, text),
  public.set_group_admin(uuid, uuid, boolean), public.leave_friend_group(uuid, uuid), public.my_friend_groups(date) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.invite_to_group(uuid, uuid[]), public.create_friend_group(text, uuid[], text, text), public.update_friend_group(uuid, text, text, text),
  public.set_group_admin(uuid, uuid, boolean), public.leave_friend_group(uuid, uuid), public.my_friend_groups(date) TO authenticated;
