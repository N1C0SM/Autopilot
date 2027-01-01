-- Chat de grupo (dueño, 01-01-2027: «sin Plus los amigos no valen para nada… tendrías que tener un chat de grupo»). Gratis.
-- Se lee y se escribe solo por las funciones de aquí: quien está dentro, desde que entró, y sin lo de quien ha bloqueado (o le ha bloqueado).
-- Además, al acabar un entreno se publica solo «Ana ha entrenado Push» (nunca kilos ni ejercicios); se apaga en Privacidad.
CREATE TABLE IF NOT EXISTS public.group_messages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id uuid NOT NULL REFERENCES public.friend_groups(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  kind text NOT NULL DEFAULT 'text' CHECK (kind IN ('text', 'workout')),
  body text NOT NULL CHECK (length(body) <= 500),
  workout_day date,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX IF NOT EXISTS group_messages_group_idx ON public.group_messages (group_id, created_at DESC);
CREATE INDEX IF NOT EXISTS group_messages_user_idx ON public.group_messages (user_id, created_at DESC);
-- Un aviso por persona y día: dos sesiones el mismo día no llenan el chat.
CREATE UNIQUE INDEX IF NOT EXISTS group_messages_workout_idx ON public.group_messages (group_id, user_id, workout_day) WHERE kind = 'workout';
CREATE TABLE IF NOT EXISTS public.group_message_cheers (
  message_id uuid NOT NULL REFERENCES public.group_messages(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  PRIMARY KEY (message_id, user_id)
);
ALTER TABLE public.group_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.group_message_cheers ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.group_messages, public.group_message_cheers FROM anon, authenticated;
GRANT ALL ON public.group_messages, public.group_message_cheers TO service_role;

ALTER TABLE public.friend_group_members ADD COLUMN IF NOT EXISTS read_at timestamptz, ADD COLUMN IF NOT EXISTS muted boolean NOT NULL DEFAULT false;
-- De qué habla un aviso (el grupo o el mensaje): para no repetirlo y quitarlo al leerlo.
ALTER TABLE public.notifications ADD COLUMN IF NOT EXISTS ref uuid;
-- El mensaje denunciado, para poder borrarlo desde Admin.
ALTER TABLE public.user_feedback ADD COLUMN IF NOT EXISTS chat_message uuid REFERENCES public.group_messages(id) ON DELETE SET NULL;
ALTER TABLE public.friend_showcase ADD COLUMN IF NOT EXISTS workouts_public boolean NOT NULL DEFAULT true;

-- Solo para las funciones de aquí.
CREATE OR REPLACE FUNCTION public.in_group(_group uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (SELECT 1 FROM public.friend_group_members m WHERE m.group_id = _group AND m.user_id = auth.uid() AND m.joined_at IS NOT NULL);
$$;
-- El nombre con el que se te ve en un grupo: el tuyo si lo enseñas; si no, tu usuario.
CREATE OR REPLACE FUNCTION public.group_name_of(_user uuid)
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT coalesce((SELECT split_part(btrim(p.name), ' ', 1) FROM public.profiles p WHERE p.user_id = _user AND p.name_public AND coalesce(btrim(p.name), '') <> ''),
                  (SELECT '@' || u.username FROM public.usernames u WHERE u.user_id = _user), 'Alguien');
$$;
-- Filtro de insultos graves: se tapan, no se bloquea el mensaje.
CREATE OR REPLACE FUNCTION public.clean_chat_text(_text text)
RETURNS text LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
  SELECT regexp_replace(btrim(left(btrim(coalesce(_text, '')), 500)),
    '\m(hij[oa]s? de (la gran )?puta|maric[oó]n(es)?|negratas?|sudacas?|subnormal(es)?|zorras?|putas?|su[ií]c[ií]date|m[aá]tate|nigg(er|a)s?|fagg?ots?|kill yourself)\M', '***', 'gi');
$$;

-- El chat: los cincuenta últimos mensajes (o los anteriores a `p_before`), del más viejo al más nuevo. Al abrirlo quedan leídos.
CREATE OR REPLACE FUNCTION public.group_chat(p_group uuid, p_before timestamptz DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me uuid := auth.uid(); v_joined timestamptz; v_muted boolean; v_list jsonb; v_more boolean; v_last timestamptz;
BEGIN
  IF v_me IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  SELECT m.joined_at, m.muted INTO v_joined, v_muted FROM public.friend_group_members m WHERE m.group_id = p_group AND m.user_id = v_me AND m.joined_at IS NOT NULL;
  IF v_joined IS NULL THEN RETURN NULL; END IF;
  WITH page AS (
    SELECT g.* FROM public.group_messages g
    WHERE g.group_id = p_group AND g.created_at >= v_joined AND (p_before IS NULL OR g.created_at < p_before) AND NOT public.are_blocked(v_me, g.user_id)
    ORDER BY g.created_at DESC, g.id LIMIT 51
  ), shown AS (SELECT * FROM page ORDER BY created_at DESC, id LIMIT 50)
  SELECT coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'user_id', s.user_id, 'name', public.group_name_of(s.user_id), 'kind', s.kind, 'body', s.body, 'at', s.created_at, 'is_me', s.user_id = v_me,
           'cheers', (SELECT count(*) FROM public.group_message_cheers c WHERE c.message_id = s.id), 'cheered', EXISTS (SELECT 1 FROM public.group_message_cheers c WHERE c.message_id = s.id AND c.user_id = v_me))
           ORDER BY s.created_at, s.id), '[]'::jsonb), (SELECT count(*) > 50 FROM page), max(s.created_at) INTO v_list, v_more, v_last FROM shown s;
  IF p_before IS NULL AND v_last IS NOT NULL THEN
    UPDATE public.friend_group_members SET read_at = v_last WHERE group_id = p_group AND user_id = v_me AND (read_at IS NULL OR read_at < v_last);
    IF FOUND THEN DELETE FROM public.notifications n WHERE n.user_id = v_me AND n.type = 'group_message' AND n.ref = p_group; END IF;
  END IF;
  RETURN jsonb_build_object('messages', v_list, 'more', v_more, 'muted', v_muted);
END $$;

-- Escribir. El identificador lo pone quien escribe: reintentar no lo repite. 'sent', 'missing' (ya no estás) o 'limit'.
-- A cada uno, un solo aviso sin leer por grupo, con lo último que se ha dicho; a quien lo tiene silenciado, ninguno.
CREATE OR REPLACE FUNCTION public.send_group_message(p_group uuid, p_id uuid, p_body text)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me uuid := auth.uid(); v_body text := public.clean_chat_text(p_body); v_new boolean; v_title text; v_line text; v_who uuid;
BEGIN
  IF v_me IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  IF v_body = '' OR p_id IS NULL OR NOT public.in_group(p_group) THEN RETURN 'missing'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(v_me::text, 4));
  IF (SELECT count(*) FROM public.group_messages g WHERE g.user_id = v_me AND g.created_at > now() - interval '1 minute') >= 20
    OR (SELECT count(*) FROM public.group_messages g WHERE g.user_id = v_me AND g.created_at > now() - interval '1 day') >= 500 THEN RETURN 'limit'; END IF;
  INSERT INTO public.group_messages (id, group_id, user_id, body) VALUES (p_id, p_group, v_me, v_body) ON CONFLICT (id) DO NOTHING RETURNING true INTO v_new;
  IF v_new IS NULL THEN RETURN 'sent'; END IF;
  SELECT '«' || g.name || '»' INTO v_title FROM public.friend_groups g WHERE g.id = p_group;
  v_line := left(public.group_name_of(v_me) || ': ' || v_body, 140);
  FOR v_who IN SELECT m.user_id FROM public.friend_group_members m WHERE m.group_id = p_group AND m.joined_at IS NOT NULL AND m.user_id <> v_me AND NOT m.muted AND NOT public.are_blocked(v_me, m.user_id) LOOP
    UPDATE public.notifications n SET message = v_line, title = v_title, created_at = now() WHERE n.user_id = v_who AND n.type = 'group_message' AND n.ref = p_group AND NOT n.read;
    IF NOT FOUND THEN INSERT INTO public.notifications (user_id, type, title, message, ref) VALUES (v_who, 'group_message', v_title, v_line, p_group); END IF;
  END LOOP;
  RETURN 'sent';
END $$;

-- Borrar: lo tuyo, lo de cualquiera si administras el grupo, y lo denunciado desde Admin.
CREATE OR REPLACE FUNCTION public.delete_group_message(p_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me uuid := auth.uid();
BEGIN
  IF v_me IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  DELETE FROM public.group_messages g WHERE g.id = p_id AND (g.user_id = v_me OR public.is_group_admin(g.group_id) OR public.has_role(v_me, 'admin'::public.app_role));
  RETURN FOUND;
END $$;

-- Animar a quien ha entrenado. Se le avisa una sola vez por entreno.
CREATE OR REPLACE FUNCTION public.cheer_workout(p_id uuid, p_on boolean DEFAULT true)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me uuid := auth.uid(); v_who uuid; v_group uuid;
BEGIN
  IF v_me IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  SELECT g.user_id, g.group_id INTO v_who, v_group FROM public.group_messages g WHERE g.id = p_id AND g.kind = 'workout';
  IF v_who IS NULL OR v_who = v_me OR NOT public.in_group(v_group) OR public.are_blocked(v_me, v_who) THEN RETURN false; END IF;
  IF p_on IS NOT TRUE THEN DELETE FROM public.group_message_cheers WHERE message_id = p_id AND user_id = v_me; RETURN true; END IF;
  INSERT INTO public.group_message_cheers (message_id, user_id) VALUES (p_id, v_me) ON CONFLICT DO NOTHING;
  IF FOUND AND EXISTS (SELECT 1 FROM public.friend_group_members m WHERE m.group_id = v_group AND m.user_id = v_who AND m.joined_at IS NOT NULL AND NOT m.muted)
    AND NOT EXISTS (SELECT 1 FROM public.notifications n WHERE n.user_id = v_who AND n.type = 'group_cheer' AND n.ref = p_id) THEN
    INSERT INTO public.notifications (user_id, type, title, message, ref) VALUES (v_who, 'group_cheer', public.group_name_of(v_me) || ' te anima', 'Ha visto que has entrenado. Sigue así.', p_id);
  END IF;
  RETURN true;
END $$;

CREATE OR REPLACE FUNCTION public.mute_group(p_group uuid, p_on boolean)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  UPDATE public.friend_group_members SET muted = coalesce(p_on, false) WHERE group_id = p_group AND user_id = auth.uid() AND joined_at IS NOT NULL;
  RETURN FOUND;
END $$;

-- Cómo está cada chat: lo último y cuántos mensajes sin leer (los entrenos no cuentan como mensaje pendiente).
CREATE OR REPLACE FUNCTION public.my_group_chats()
RETURNS TABLE (group_id uuid, name text, photo_url text, unread integer, last_name text, last_kind text, last_body text, last_at timestamptz, muted boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT g.id, g.name, g.photo_url,
         (SELECT count(*)::integer FROM public.group_messages x WHERE x.group_id = g.id AND x.kind = 'text' AND x.user_id <> m.user_id AND x.created_at > greatest(m.joined_at, coalesce(m.read_at, m.joined_at)) AND NOT public.are_blocked(m.user_id, x.user_id)),
         CASE WHEN l.user_id = m.user_id THEN 'Tú' ELSE public.group_name_of(l.user_id) END, l.kind, l.body, l.created_at, m.muted
  FROM public.friend_group_members m JOIN public.friend_groups g ON g.id = m.group_id
  LEFT JOIN LATERAL (SELECT x.user_id, x.kind, x.body, x.created_at FROM public.group_messages x WHERE x.group_id = g.id AND x.created_at >= m.joined_at AND NOT public.are_blocked(m.user_id, x.user_id) ORDER BY x.created_at DESC, x.id LIMIT 1) l ON true
  WHERE m.user_id = auth.uid() AND m.joined_at IS NOT NULL;
$$;

-- «Ana ha entrenado Push»: el nombre de la sesión de su plan o de su rutina; un día de la semana a secas no dice nada y se calla.
CREATE OR REPLACE FUNCTION public.workout_session_name(_user uuid, _label text)
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT left(coalesce(
    -- El mismo nombre que enseña la app: el de la sesión o, en el plan automático, el de la rutina sin sus músculos («Full Body A»).
    (SELECT coalesce(nullif(btrim(d->>'day_title'), ''), nullif(btrim(split_part(CASE WHEN d->>'type' = 'gimnasio' THEN d->>'routine_name' ELSE d->>'sport' END, ' · ', 1)), '')) FROM public.training_plan p, jsonb_array_elements(CASE WHEN jsonb_typeof(p.workouts_json) = 'array' THEN p.workouts_json ELSE '[]'::jsonb END) d
      WHERE p.user_id = _user AND d->>'day' = _label LIMIT 1),
    CASE WHEN lower(btrim(_label)) ~ '^(lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado|domingo|libre|d[ií]a [0-9]+)' THEN '' ELSE btrim(regexp_replace(_label, '^.* · ', '')) END, ''), 60);
$$;
CREATE OR REPLACE FUNCTION public.post_workout_to_groups()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  -- Guardar el entreno manda: pase lo que pase aquí, nunca lo impide.
  BEGIN
    IF abs(NEW.completed_at - current_date) <= 1 AND coalesce((SELECT s.workouts_public FROM public.friend_showcase s WHERE s.user_id = NEW.user_id), true) THEN
      INSERT INTO public.group_messages (group_id, user_id, kind, body, workout_day)
      SELECT m.group_id, NEW.user_id, 'workout', public.workout_session_name(NEW.user_id, NEW.day_label), NEW.completed_at
      FROM public.friend_group_members m WHERE m.user_id = NEW.user_id AND m.joined_at IS NOT NULL
      ON CONFLICT DO NOTHING;
    END IF;
  EXCEPTION WHEN OTHERS THEN NULL;
  END;
  RETURN NULL;
END $$;
DROP TRIGGER IF EXISTS post_workout_to_groups ON public.day_completions;
CREATE TRIGGER post_workout_to_groups AFTER INSERT ON public.day_completions FOR EACH ROW EXECUTE FUNCTION public.post_workout_to_groups();

-- El interruptor de Privacidad. Quien llama con dos datos (una app de antes) no lo toca.
DROP FUNCTION IF EXISTS public.my_showcase();
CREATE FUNCTION public.my_showcase()
RETURNS TABLE (medals_public boolean, routines_public boolean, workouts_public boolean) LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT coalesce(s.medals_public, false), coalesce(s.routines_public, false), coalesce(s.workouts_public, true)
  FROM (SELECT auth.uid() AS id) me LEFT JOIN public.friend_showcase s ON s.user_id = me.id WHERE me.id IS NOT NULL;
$$;
DROP FUNCTION IF EXISTS public.set_my_showcase(boolean, boolean);
CREATE OR REPLACE FUNCTION public.set_my_showcase(p_medals boolean, p_routines boolean, p_workouts boolean DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  INSERT INTO public.friend_showcase (user_id, medals_public, routines_public, workouts_public) VALUES (auth.uid(), coalesce(p_medals, false), coalesce(p_routines, false), coalesce(p_workouts, true))
  ON CONFLICT (user_id) DO UPDATE SET medals_public = excluded.medals_public, routines_public = excluded.routines_public, workouts_public = coalesce(p_workouts, public.friend_showcase.workouts_public);
END $$;

-- Denunciar un mensaje: llega con lo que dice, y se puede borrar desde Admin → Sugerencias.
DROP FUNCTION IF EXISTS public.report_abuse(text, text, uuid, uuid);
CREATE OR REPLACE FUNCTION public.report_abuse(p_reason text, p_message text DEFAULT '', p_user uuid DEFAULT NULL, p_group uuid DEFAULT NULL, p_chat uuid DEFAULT NULL)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me uuid := auth.uid(); v_who text; v_group text; v_text text; v_user uuid := p_user; v_in uuid := p_group; v_said text; v_chat uuid;
BEGIN
  IF v_me IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  IF coalesce(p_reason, '') NOT IN ('offensive', 'harass', 'fake', 'other') THEN RETURN false; END IF;
  IF (SELECT count(*) FROM public.user_feedback f WHERE f.user_id = v_me AND f.kind = 'report' AND f.created_at > now() - interval '1 day') >= 10 THEN RAISE EXCEPTION 'too_many'; END IF;
  IF p_chat IS NOT NULL THEN
    SELECT g.id, g.user_id, g.group_id, left(g.body, 300) INTO v_chat, v_user, v_in, v_said FROM public.group_messages g WHERE g.id = p_chat AND public.in_group(g.group_id);
    IF v_chat IS NULL THEN RETURN false; END IF;
  END IF;
  IF v_user IS NOT NULL THEN SELECT coalesce('@' || u.username, 'Sin usuario') || ' (' || v_user || ')' INTO v_who FROM public.profiles p LEFT JOIN public.usernames u ON u.user_id = p.user_id WHERE p.user_id = v_user; END IF;
  IF v_in IS NOT NULL THEN SELECT 'Grupo «' || g.name || '» (' || g.id || ')' INTO v_group FROM public.friend_groups g JOIN public.friend_group_members m ON m.group_id = g.id AND m.user_id = v_me WHERE g.id = v_in; END IF;
  v_text := concat_ws(' · ', v_who, v_group);
  IF v_text = '' THEN RETURN false; END IF;
  INSERT INTO public.user_feedback (user_id, kind, reason, message, chat_message)
  VALUES (v_me, 'report', p_reason, left(concat_ws(E'\n', v_text, 'Mensaje: «' || nullif(v_said, '') || '»', nullif(left(btrim(coalesce(p_message, '')), 400), '')), 1000), v_chat);
  INSERT INTO public.notifications (user_id, type, title, message)
  SELECT DISTINCT r.user_id, 'feedback', 'Nueva denuncia', left(v_text, 140) FROM public.user_roles r WHERE r.role = 'admin'::public.app_role;
  RETURN true;
END $$;

REVOKE EXECUTE ON FUNCTION public.in_group(uuid), public.group_name_of(uuid), public.clean_chat_text(text), public.workout_session_name(uuid, text), public.post_workout_to_groups() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.group_chat(uuid, timestamptz), public.send_group_message(uuid, uuid, text), public.delete_group_message(uuid), public.cheer_workout(uuid, boolean), public.mute_group(uuid, boolean),
  public.my_group_chats(), public.my_showcase(), public.set_my_showcase(boolean, boolean, boolean), public.report_abuse(text, text, uuid, uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.group_chat(uuid, timestamptz), public.send_group_message(uuid, uuid, text), public.delete_group_message(uuid), public.cheer_workout(uuid, boolean), public.mute_group(uuid, boolean),
  public.my_group_chats(), public.my_showcase(), public.set_my_showcase(boolean, boolean, boolean), public.report_abuse(text, text, uuid, uuid, uuid) TO authenticated;
