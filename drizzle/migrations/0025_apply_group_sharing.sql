-- Compartir en el chat de grupo (dueño, 01-01-2027: «que la tarjeta de entreno, la del escáner y la de músculos se puedan compartir con el grupo»,
-- «subir fotos… una rutina tuya… que ponga el autor», «picarse por músculos o por medallas», «haz que enganche»).
-- Imágenes, rutinas que se guardan de un toque, la medalla que acaba de ganar alguien y el ranking por músculos y medallas.
-- La imagen vive con su mensaje: solo la lee quien puede leer el mensaje y, al borrarlo (o el grupo, o la cuenta), desaparece.
ALTER TABLE public.group_messages ADD COLUMN IF NOT EXISTS ratio real;
ALTER TABLE public.group_messages DROP CONSTRAINT IF EXISTS group_messages_kind_check;
ALTER TABLE public.group_messages ADD CONSTRAINT group_messages_kind_check CHECK (kind IN ('text', 'workout', 'image', 'routine', 'medal'));
CREATE TABLE IF NOT EXISTS public.group_message_images (
  message_id uuid PRIMARY KEY REFERENCES public.group_messages(id) ON DELETE CASCADE,
  -- JPEG en base64; la app la reduce antes de mandarla.
  data text NOT NULL CHECK (length(data) <= 900000)
);
-- La rutina de un mensaje, sin kilos. `preview` es lo justo para dibujarla en el chat; los días viajan solo al guardarla.
CREATE TABLE IF NOT EXISTS public.group_message_routines (
  message_id uuid PRIMARY KEY REFERENCES public.group_messages(id) ON DELETE CASCADE,
  name text NOT NULL, days jsonb NOT NULL, preview jsonb NOT NULL, cover_url text, print text NOT NULL, author text NOT NULL
);
ALTER TABLE public.group_message_images ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.group_message_routines ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.group_message_images, public.group_message_routines FROM PUBLIC, anon, authenticated;
GRANT ALL ON public.group_message_images, public.group_message_routines TO service_role;

-- Un solo aviso sin leer por grupo y persona, con lo último; a quien lo tiene silenciado, ninguno.
CREATE OR REPLACE FUNCTION public.tell_group(_group uuid, _line text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me uuid := auth.uid(); v_title text; v_who uuid;
BEGIN
  SELECT '«' || g.name || '»' INTO v_title FROM public.friend_groups g WHERE g.id = _group;
  FOR v_who IN SELECT m.user_id FROM public.friend_group_members m WHERE m.group_id = _group AND m.joined_at IS NOT NULL AND m.user_id <> v_me AND NOT m.muted AND NOT public.are_blocked(v_me, m.user_id) LOOP
    UPDATE public.notifications n SET message = _line, title = v_title, created_at = now() WHERE n.user_id = v_who AND n.type = 'group_message' AND n.ref = _group AND NOT n.read;
    IF NOT FOUND THEN INSERT INTO public.notifications (user_id, type, title, message, ref) VALUES (v_who, 'group_message', v_title, _line, _group); END IF;
  END LOOP;
END $$;
-- Quien puede leer un mensaje: está dentro desde antes de que se dijera y no hay bloqueo.
CREATE OR REPLACE FUNCTION public.sees_group_message(_message uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (SELECT 1 FROM public.group_messages g JOIN public.friend_group_members m ON m.group_id = g.group_id AND m.user_id = auth.uid() AND m.joined_at IS NOT NULL AND g.created_at >= m.joined_at
    WHERE g.id = _message AND NOT public.are_blocked(auth.uid(), g.user_id));
$$;

-- Mandar una imagen. Como escribir: reintentar no la repite y a cada uno le llega un solo aviso sin leer por grupo.
CREATE OR REPLACE FUNCTION public.send_group_image(p_group uuid, p_id uuid, p_image text, p_ratio real)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me uuid := auth.uid(); v_new boolean;
BEGIN
  IF v_me IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  IF p_id IS NULL OR NOT public.in_group(p_group) THEN RETURN 'missing'; END IF;
  IF p_image IS NULL OR length(p_image) > 900000 OR left(p_image, 4) <> '/9j/' OR p_image !~ '^[A-Za-z0-9+/]+=*$' OR p_ratio IS NULL OR NOT (p_ratio BETWEEN 0.3 AND 3) THEN RETURN 'invalid'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(v_me::text, 4));
  INSERT INTO public.group_messages (id, group_id, user_id, kind, body, ratio) VALUES (p_id, p_group, v_me, 'image', 'Imagen', p_ratio) ON CONFLICT (id) DO NOTHING RETURNING true INTO v_new;
  IF v_new IS NULL THEN RETURN 'sent'; END IF;
  IF (SELECT count(*) FROM public.group_messages g WHERE g.user_id = v_me AND g.kind = 'image' AND g.created_at > now() - interval '1 day') > 20 THEN
    DELETE FROM public.group_messages g WHERE g.id = p_id;
    RETURN 'limit';
  END IF;
  INSERT INTO public.group_message_images (message_id, data) VALUES (p_id, p_image);
  PERFORM public.tell_group(p_group, public.group_name_of(v_me) || ' ha enviado una imagen');
  RETURN 'sent';
END $$;

-- Verla: quien ve el mensaje o, si alguien la ha denunciado, quien administra la app.
CREATE OR REPLACE FUNCTION public.group_image(p_id uuid)
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT i.data FROM public.group_message_images i WHERE i.message_id = p_id AND (public.sees_group_message(p_id)
    OR (public.has_role(auth.uid(), 'admin'::public.app_role) AND EXISTS (SELECT 1 FROM public.user_feedback f WHERE f.chat_message = p_id)));
$$;

-- De quién es una rutina: de quien la publicó en Comunidad (las nuestras, Autopilot), de quien firmaba al pasarla en un grupo tuyo o,
-- si la ha hecho el autopiloto, Autopilot. Si no, de quien la manda.
CREATE OR REPLACE FUNCTION public.routine_author(_print text, _made_by_app boolean)
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT coalesce(
    (SELECT coalesce(nullif(btrim(t.author_name), ''), 'Autopilot') FROM public.routine_templates t WHERE t.is_public AND public.routine_print(t.days) = _print LIMIT 1),
    (SELECT r.author FROM public.group_message_routines r JOIN public.group_messages g ON g.id = r.message_id WHERE r.print = _print AND public.in_group(g.group_id) ORDER BY g.created_at LIMIT 1),
    CASE WHEN _made_by_app THEN 'Autopilot' END, public.group_name_of(auth.uid()));
$$;
-- Pasar una rutina al grupo: sale en su chat, con su autor, y cada uno la guarda si quiere (antes aparecía en Entreno de todos). Devuelve a cuántos llega.
CREATE OR REPLACE FUNCTION public.share_routine_with_group(_group uuid, _name text, _days jsonb, _cover text DEFAULT NULL, _source text DEFAULT NULL)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE _me uuid := auth.uid(); _clean jsonb; _print text; _id uuid := gen_random_uuid(); _app boolean;
BEGIN
  IF _me IS NULL THEN RAISE EXCEPTION 'not_authenticated'; END IF;
  IF NOT public.in_group(_group) THEN RAISE EXCEPTION 'not_in_group'; END IF;
  _name := left(coalesce(nullif(trim(_name), ''), 'Rutina'), 60);
  IF jsonb_typeof(_days) IS DISTINCT FROM 'array' OR pg_column_size(_days) > 200000 THEN RAISE EXCEPTION 'invalid_routine'; END IF;
  IF jsonb_array_length(_days) NOT BETWEEN 1 AND 7 OR EXISTS (SELECT 1 FROM jsonb_array_elements(_days) d
     WHERE jsonb_typeof(d->'exercises') IS DISTINCT FROM 'array' OR d->'exercises' = '[]'::jsonb) THEN RAISE EXCEPTION 'invalid_routine'; END IF;
  IF _cover IS NOT NULL AND (_cover !~ '^https://' OR position('/avatars/' || _me::text || '/' IN _cover) = 0) THEN _cover := NULL; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(_me::text, 4));
  IF (SELECT count(*) FROM public.group_messages g WHERE g.user_id = _me AND g.kind = 'routine' AND g.created_at > now() - interval '1 day') >= 20 THEN RAISE EXCEPTION 'too_many'; END IF;
  _app := NOT EXISTS (SELECT 1 FROM jsonb_array_elements(_days) d WHERE d->>'custom' = 'true');
  _clean := public.clean_routine_days(_days, _name);
  _print := public.routine_print(_clean);
  INSERT INTO public.group_messages (id, group_id, user_id, kind, body) VALUES (_id, _group, _me, 'routine', _name);
  INSERT INTO public.group_message_routines (message_id, name, days, preview, cover_url, print, author)
  SELECT _id, _name, _clean, (SELECT jsonb_agg(d || jsonb_build_object('exercises', jsonb_path_query_array(d->'exercises', '$[0 to 1]')) ORDER BY o) FROM jsonb_array_elements(_clean) WITH ORDINALITY AS x(d, o)),
         _cover, _print, public.routine_author(_print, _app);
  PERFORM public.tell_group(_group, public.group_name_of(_me) || ' comparte la rutina «' || _name || '»');
  RETURN greatest(1, (SELECT count(*)::integer FROM public.friend_group_members m WHERE m.group_id = _group AND m.joined_at IS NOT NULL AND m.user_id <> _me));
END $$;
-- Guardarla: devuelve la rutina entera y apunta quién la tiene. Quien la mandó se entera una vez por persona.
CREATE OR REPLACE FUNCTION public.save_group_routine(p_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me uuid := auth.uid(); v_who uuid; r record;
BEGIN
  IF v_me IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  SELECT x.name, x.days, x.cover_url, x.author INTO r FROM public.group_message_routines x WHERE x.message_id = p_id AND public.sees_group_message(p_id);
  IF NOT FOUND THEN RETURN NULL; END IF;
  SELECT g.user_id INTO v_who FROM public.group_messages g WHERE g.id = p_id;
  IF v_who <> v_me THEN
    INSERT INTO public.group_message_cheers (message_id, user_id) VALUES (p_id, v_me) ON CONFLICT DO NOTHING;
    IF FOUND THEN INSERT INTO public.notifications (user_id, type, title, message, ref) VALUES (v_who, 'group_cheer', public.group_name_of(v_me) || ' ha guardado tu rutina', '«' || r.name || '», la que pasaste al grupo.', p_id); END IF;
  END IF;
  RETURN jsonb_build_object('name', r.name, 'days', r.days, 'cover_url', r.cover_url, 'author', r.author);
END $$;

-- Una medalla nueva sale en tus grupos, como un entreno: con su nombre solo si enseñas tus medallas, y nunca las de la primera vez que se cuentan.
CREATE OR REPLACE FUNCTION public.post_medals_to_groups()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_new text;
BEGIN
  BEGIN
    IF OLD.medals <> '[]'::jsonb AND NEW.medals <> OLD.medals AND NEW.workouts_public THEN
      SELECT min(x.id) INTO v_new FROM (SELECT jsonb_array_elements_text(NEW.medals) AS id EXCEPT SELECT jsonb_array_elements_text(OLD.medals)) x;
      IF v_new IS NOT NULL THEN
        INSERT INTO public.group_messages (group_id, user_id, kind, body)
        SELECT m.group_id, NEW.user_id, 'medal', CASE WHEN NEW.medals_public THEN v_new ELSE '' END FROM public.friend_group_members m WHERE m.user_id = NEW.user_id AND m.joined_at IS NOT NULL;
      END IF;
    END IF;
  EXCEPTION WHEN OTHERS THEN NULL;
  END;
  RETURN NULL;
END $$;
DROP TRIGGER IF EXISTS post_medals_to_groups ON public.friend_showcase;
CREATE TRIGGER post_medals_to_groups AFTER UPDATE OF medals ON public.friend_showcase FOR EACH ROW EXECUTE FUNCTION public.post_medals_to_groups();

-- El chat dice además la forma de cada imagen, para guardarle el sitio. Lo demás, igual.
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
  SELECT coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'user_id', s.user_id, 'name', public.group_name_of(s.user_id), 'kind', s.kind, 'body', s.body, 'ratio', s.ratio,
           'routine', (SELECT jsonb_build_object('author', r.author, 'cover_url', r.cover_url, 'days', r.preview) FROM public.group_message_routines r WHERE r.message_id = s.id), 'at', s.created_at, 'is_me', s.user_id = v_me,
           'cheers', (SELECT count(*) FROM public.group_message_cheers c WHERE c.message_id = s.id), 'cheered', EXISTS (SELECT 1 FROM public.group_message_cheers c WHERE c.message_id = s.id AND c.user_id = v_me))
           ORDER BY s.created_at, s.id), '[]'::jsonb), (SELECT count(*) > 50 FROM page), max(s.created_at) INTO v_list, v_more, v_last FROM shown s;
  IF p_before IS NULL AND v_last IS NOT NULL THEN
    UPDATE public.friend_group_members SET read_at = v_last WHERE group_id = p_group AND user_id = v_me AND (read_at IS NULL OR read_at < v_last);
    IF FOUND THEN DELETE FROM public.notifications n WHERE n.user_id = v_me AND n.type = 'group_message' AND n.ref = p_group; END IF;
  END IF;
  RETURN jsonb_build_object('messages', v_list, 'more', v_more, 'muted', v_muted);
END $$;

-- Una imagen y una rutina también cuentan como mensaje sin leer.
CREATE OR REPLACE FUNCTION public.my_group_chats()
RETURNS TABLE (group_id uuid, name text, photo_url text, unread integer, last_name text, last_kind text, last_body text, last_at timestamptz, muted boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT g.id, g.name, g.photo_url,
         (SELECT count(*)::integer FROM public.group_messages x WHERE x.group_id = g.id AND x.kind IN ('text', 'image', 'routine') AND x.user_id <> m.user_id AND x.created_at > greatest(m.joined_at, coalesce(m.read_at, m.joined_at)) AND NOT public.are_blocked(m.user_id, x.user_id)),
         CASE WHEN l.user_id = m.user_id THEN 'Tú' ELSE public.group_name_of(l.user_id) END, l.kind, l.body, l.created_at, m.muted
  FROM public.friend_group_members m JOIN public.friend_groups g ON g.id = m.group_id
  LEFT JOIN LATERAL (SELECT x.user_id, x.kind, x.body, x.created_at FROM public.group_messages x WHERE x.group_id = g.id AND x.created_at >= m.joined_at AND NOT public.are_blocked(m.user_id, x.user_id) ORDER BY x.created_at DESC, x.id LIMIT 1) l ON true
  WHERE m.user_id = auth.uid() AND m.joined_at IS NOT NULL;
$$;

-- También se anima una medalla.
CREATE OR REPLACE FUNCTION public.cheer_workout(p_id uuid, p_on boolean DEFAULT true)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me uuid := auth.uid(); v_who uuid; v_group uuid; v_kind text;
BEGIN
  IF v_me IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  SELECT g.user_id, g.group_id, g.kind INTO v_who, v_group, v_kind FROM public.group_messages g WHERE g.id = p_id AND g.kind IN ('workout', 'medal');
  IF v_who IS NULL OR v_who = v_me OR NOT public.in_group(v_group) OR public.are_blocked(v_me, v_who) THEN RETURN false; END IF;
  IF p_on IS NOT TRUE THEN DELETE FROM public.group_message_cheers WHERE message_id = p_id AND user_id = v_me; RETURN true; END IF;
  INSERT INTO public.group_message_cheers (message_id, user_id) VALUES (p_id, v_me) ON CONFLICT DO NOTHING;
  IF FOUND AND EXISTS (SELECT 1 FROM public.friend_group_members m WHERE m.group_id = v_group AND m.user_id = v_who AND m.joined_at IS NOT NULL AND NOT m.muted)
    AND NOT EXISTS (SELECT 1 FROM public.notifications n WHERE n.user_id = v_who AND n.type = 'group_cheer' AND n.ref = p_id) THEN
    INSERT INTO public.notifications (user_id, type, title, message, ref) VALUES (v_who, 'group_cheer', public.group_name_of(v_me) || ' te anima', CASE WHEN v_kind = 'medal' THEN 'Ha visto tu medalla nueva.' ELSE 'Ha visto que has entrenado. Sigue así.' END, p_id);
  END IF;
  RETURN true;
END $$;

-- El ranking dice además cuántas medallas tiene cada uno y cuántos niveles suma entre todos sus músculos (Bronce, 1; Diamante, 5). Sigue siendo de Plus.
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
      'medals', coalesce((SELECT jsonb_array_length(s.medals) FROM public.friend_showcase s WHERE s.user_id = p.id), 0),
      'muscles', coalesce((SELECT sum(l.value::integer + 1) FROM public.friend_codes c, jsonb_each_text(c.muscle_levels) l WHERE c.user_id = p.id), 0),
      'week', (SELECT count(*) FROM done d WHERE d.user_id = p.id AND d.completed_at >= day.week),
      'month', (SELECT count(*) FROM done d WHERE d.user_id = p.id AND d.completed_at >= day.month),
      'total', (SELECT count(*) FROM done d WHERE d.user_id = p.id),
      'last_week', (SELECT count(*) FROM done d WHERE d.user_id = p.id AND d.completed_at >= day.week - 7 AND d.completed_at < day.week)))
    FROM people p, day), '[]'::jsonb)) ELSE '{"plus": false, "rows": []}'::jsonb END;
$$;

REVOKE EXECUTE ON FUNCTION public.tell_group(uuid, text), public.sees_group_message(uuid), public.routine_author(text, boolean), public.post_medals_to_groups() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.save_group_routine(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_group_routine(uuid) TO authenticated;
REVOKE EXECUTE ON FUNCTION public.send_group_image(uuid, uuid, text, real), public.group_image(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.send_group_image(uuid, uuid, text, real), public.group_image(uuid) TO authenticated;
