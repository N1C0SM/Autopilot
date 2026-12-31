-- 31-12-2026 (dueño): 1) El ranking y comparar músculos, en el grupo y con un amigo, son de Plus. El ranking cuenta la semana, el mes y
-- siempre, y dice quién ganó la semana pasada. Añadir amigos, los grupos y pasar rutinas siguen gratis. 2) Bloquear y denunciar.
CREATE TABLE IF NOT EXISTS public.user_blocks (
  blocker uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  blocked uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (blocker, blocked), CHECK (blocker <> blocked)
);
CREATE INDEX IF NOT EXISTS user_blocks_blocked_idx ON public.user_blocks (blocked);
ALTER TABLE public.user_blocks ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.user_blocks FROM anon, authenticated;
GRANT ALL ON public.user_blocks TO service_role;

-- Solo para las funciones de aquí.
CREATE OR REPLACE FUNCTION public.has_social_plus()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT auth.uid() IS NOT NULL AND (public.has_active_nutrition_access(auth.uid()) OR coalesce(public.get_free_campaign(), false));
$$;
CREATE OR REPLACE FUNCTION public.are_blocked(_a uuid, _b uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (SELECT 1 FROM public.user_blocks b WHERE (b.blocker = _a AND b.blocked = _b) OR (b.blocker = _b AND b.blocked = _a));
$$;

-- Con alguien bloqueado no hay amistad, solicitud ni rutina, venga de donde venga. En silencio: a quien está bloqueado no se le dice.
CREATE OR REPLACE FUNCTION public.skip_blocked()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v jsonb := to_jsonb(NEW);
BEGIN
  IF public.are_blocked(coalesce(v->>'user_a', v->>'from_user')::uuid, coalesce(v->>'user_b', v->>'to_user')::uuid) THEN RETURN NULL; END IF;
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS skip_blocked ON public.friendships;
CREATE TRIGGER skip_blocked BEFORE INSERT ON public.friendships FOR EACH ROW EXECUTE FUNCTION public.skip_blocked();
DROP TRIGGER IF EXISTS skip_blocked ON public.friend_requests;
CREATE TRIGGER skip_blocked BEFORE INSERT ON public.friend_requests FOR EACH ROW EXECUTE FUNCTION public.skip_blocked();
DROP TRIGGER IF EXISTS skip_blocked ON public.routine_shares;
CREATE TRIGGER skip_blocked BEFORE INSERT ON public.routine_shares FOR EACH ROW EXECUTE FUNCTION public.skip_blocked();

-- Bloquear: dejáis de ser amigos, se borra lo pendiente entre los dos y en un grupo común no os veis. Desbloquear no devuelve la amistad.
CREATE OR REPLACE FUNCTION public.block_user(p_user uuid, p_on boolean DEFAULT true)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me uuid := auth.uid();
BEGIN
  IF v_me IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  IF p_user IS NULL OR p_user = v_me OR NOT EXISTS (SELECT 1 FROM public.profiles p WHERE p.user_id = p_user) THEN RETURN false; END IF;
  IF p_on IS NOT TRUE THEN DELETE FROM public.user_blocks WHERE blocker = v_me AND blocked = p_user; RETURN true; END IF;
  INSERT INTO public.user_blocks (blocker, blocked) VALUES (v_me, p_user) ON CONFLICT DO NOTHING;
  PERFORM public.remove_friend(p_user);
  DELETE FROM public.friend_requests r WHERE (r.from_user = v_me AND r.to_user = p_user) OR (r.from_user = p_user AND r.to_user = v_me);
  DELETE FROM public.routine_shares s WHERE NOT s.accepted AND ((s.from_user = v_me AND s.to_user = p_user) OR (s.from_user = p_user AND s.to_user = v_me));
  DELETE FROM public.friend_group_members m WHERE m.joined_at IS NULL AND m.declined_at IS NULL AND ((m.user_id = v_me AND m.invited_by = p_user) OR (m.user_id = p_user AND m.invited_by = v_me));
  RETURN true;
END $$;
CREATE OR REPLACE FUNCTION public.my_blocks()
RETURNS TABLE (user_id uuid, name text) LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT b.blocked, coalesce('@' || u.username, 'Alguien') FROM public.user_blocks b LEFT JOIN public.usernames u ON u.user_id = b.blocked WHERE b.blocker = auth.uid() ORDER BY b.created_at DESC;
$$;

-- Denunciar a una persona o a un grupo: llega a Admin → Sugerencias y avisa a los admins. Nadie más se entera.
ALTER TABLE public.user_feedback DROP CONSTRAINT IF EXISTS user_feedback_kind_check, DROP CONSTRAINT IF EXISTS user_feedback_reason_check;
ALTER TABLE public.user_feedback ADD CONSTRAINT user_feedback_kind_check CHECK (kind IN ('idea', 'bug', 'other', 'cancel', 'report')),
  ADD CONSTRAINT user_feedback_reason_check CHECK (reason IN ('price', 'use', 'missing', 'bug', 'other', 'offensive', 'harass', 'fake'));
CREATE OR REPLACE FUNCTION public.report_abuse(p_reason text, p_message text DEFAULT '', p_user uuid DEFAULT NULL, p_group uuid DEFAULT NULL)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me uuid := auth.uid(); v_who text; v_group text; v_text text;
BEGIN
  IF v_me IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  IF coalesce(p_reason, '') NOT IN ('offensive', 'harass', 'fake', 'other') THEN RETURN false; END IF;
  IF (SELECT count(*) FROM public.user_feedback f WHERE f.user_id = v_me AND f.kind = 'report' AND f.created_at > now() - interval '1 day') >= 10 THEN RAISE EXCEPTION 'too_many'; END IF;
  IF p_user IS NOT NULL THEN SELECT coalesce('@' || u.username, 'Sin usuario') || ' (' || p_user || ')' INTO v_who FROM public.profiles p LEFT JOIN public.usernames u ON u.user_id = p.user_id WHERE p.user_id = p_user; END IF;
  IF p_group IS NOT NULL THEN SELECT 'Grupo «' || g.name || '» (' || g.id || ')' INTO v_group FROM public.friend_groups g JOIN public.friend_group_members m ON m.group_id = g.id AND m.user_id = v_me WHERE g.id = p_group; END IF;
  v_text := concat_ws(' · ', v_who, v_group);
  IF v_text = '' THEN RETURN false; END IF;
  INSERT INTO public.user_feedback (user_id, kind, reason, message) VALUES (v_me, 'report', p_reason, left(concat_ws(E'\n', v_text, nullif(left(btrim(coalesce(p_message, '')), 600), '')), 1000));
  INSERT INTO public.notifications (user_id, type, title, message)
  SELECT DISTINCT r.user_id, 'feedback', 'Nueva denuncia', left(v_text, 140) FROM public.user_roles r WHERE r.role = 'admin'::public.app_role;
  RETURN true;
END $$;

-- El ranking por días entrenados: del grupo o, sin él, tuyo y de tus amigos. Sin Plus, `plus` es falso y no viaja ninguna cifra.
CREATE OR REPLACE FUNCTION public.social_ranking(p_group uuid DEFAULT NULL, p_today date DEFAULT current_date)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  WITH day AS (
    SELECT t.today, date_trunc('week', t.today::timestamp)::date AS week, date_trunc('month', t.today::timestamp)::date AS month
    FROM (SELECT least(greatest(p_today, current_date - 1), current_date + 1) AS today) t
  ), people AS (
    SELECT auth.uid() AS id WHERE auth.uid() IS NOT NULL AND p_group IS NULL
    UNION SELECT CASE WHEN f.user_a = auth.uid() THEN f.user_b ELSE f.user_a END FROM public.friendships f WHERE p_group IS NULL AND auth.uid() IN (f.user_a, f.user_b)
    UNION SELECT m.user_id FROM public.friend_group_members m WHERE m.group_id = p_group AND m.joined_at IS NOT NULL AND NOT public.are_blocked(auth.uid(), m.user_id)
      AND EXISTS (SELECT 1 FROM public.friend_group_members me WHERE me.group_id = p_group AND me.user_id = auth.uid() AND me.joined_at IS NOT NULL)
  ), done AS (
    -- Días distintos: dos sesiones el mismo día cuentan una vez.
    SELECT DISTINCT d.user_id, d.completed_at FROM public.day_completions d JOIN people p ON p.id = d.user_id, day WHERE d.completed_at <= day.today
  )
  SELECT CASE WHEN public.has_social_plus() THEN jsonb_build_object('plus', true, 'rows', coalesce((
    SELECT jsonb_agg(jsonb_build_object('user_id', p.id, 'is_me', p.id = auth.uid(),
      'week', (SELECT count(*) FROM done d WHERE d.user_id = p.id AND d.completed_at >= day.week),
      'month', (SELECT count(*) FROM done d WHERE d.user_id = p.id AND d.completed_at >= day.month),
      'total', (SELECT count(*) FROM done d WHERE d.user_id = p.id),
      'last_week', (SELECT count(*) FROM done d WHERE d.user_id = p.id AND d.completed_at >= day.week - 7 AND d.completed_at < day.week)))
    FROM people p, day), '[]'::jsonb)) ELSE '{"plus": false, "rows": []}'::jsonb END;
$$;

-- Lo que ya había y ahora pide Plus.
CREATE OR REPLACE FUNCTION public.get_friend_muscle_levels(p_friend uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT c.muscle_levels FROM public.friend_codes c
  WHERE c.user_id = p_friend AND public.has_social_plus() AND EXISTS (
    SELECT 1 FROM public.friendships f WHERE f.user_a = least(auth.uid(), p_friend) AND f.user_b = greatest(auth.uid(), p_friend));
$$;
CREATE OR REPLACE FUNCTION public.group_muscle_levels(p_group uuid)
RETURNS TABLE (user_id uuid, levels jsonb) LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT m.user_id, coalesce(c.muscle_levels, '{}'::jsonb)
  FROM public.friend_group_members m LEFT JOIN public.friend_codes c ON c.user_id = m.user_id
  WHERE m.group_id = p_group AND m.joined_at IS NOT NULL AND public.has_social_plus() AND NOT public.are_blocked(auth.uid(), m.user_id) AND EXISTS (
    SELECT 1 FROM public.friend_group_members me WHERE me.group_id = p_group AND me.user_id = auth.uid() AND me.joined_at IS NOT NULL);
$$;
ALTER FUNCTION public.get_friend_ranking(date) RENAME TO friend_ranking_all;
CREATE FUNCTION public.get_friend_ranking(p_today date DEFAULT current_date)
RETURNS TABLE (user_id uuid, name text, workouts integer, is_me boolean) LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT * FROM public.friend_ranking_all(p_today) WHERE public.has_social_plus();
$$;
-- En un grupo, quien has bloqueado (o te ha bloqueado) no sale; sin Plus, tampoco los días de nadie ni un orden que los cuente.
ALTER FUNCTION public.my_friend_groups(date) RENAME TO friend_groups_all;
CREATE FUNCTION public.my_friend_groups(p_today date DEFAULT current_date)
RETURNS TABLE (id uuid, name text, mine boolean, joined boolean, from_name text, size integer, people jsonb, waiting jsonb, description text, photo_url text, pending jsonb)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT g.id, g.name, g.mine, g.joined, g.from_name, g.size,
         coalesce((SELECT jsonb_agg(CASE WHEN plus.on THEN x.p ELSE x.p || '{"workouts": 0}'::jsonb END ORDER BY CASE WHEN plus.on THEN x.n END, x.p->>'name') FROM jsonb_array_elements(g.people) WITH ORDINALITY AS x(p, n) WHERE NOT public.are_blocked(auth.uid(), (x.p->>'user_id')::uuid)), '[]'::jsonb),
         g.waiting, g.description, g.photo_url, g.pending
  FROM public.friend_groups_all(p_today) g, (SELECT public.has_social_plus() AS on) plus;
$$;

REVOKE EXECUTE ON FUNCTION public.has_social_plus(), public.are_blocked(uuid, uuid), public.skip_blocked(), public.friend_ranking_all(date), public.friend_groups_all(date) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.block_user(uuid, boolean), public.my_blocks(), public.report_abuse(text, text, uuid, uuid), public.social_ranking(uuid, date), public.get_friend_muscle_levels(uuid),
  public.group_muscle_levels(uuid), public.get_friend_ranking(date), public.my_friend_groups(date) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.block_user(uuid, boolean), public.my_blocks(), public.report_abuse(text, text, uuid, uuid), public.social_ranking(uuid, date), public.get_friend_muscle_levels(uuid),
  public.group_muscle_levels(uuid), public.get_friend_ranking(date), public.my_friend_groups(date) TO authenticated;
