-- «Mi último entreno» se manda con todas sus tarjetas (dueño, 02-01-2027: «al compartir mi último entreno compartes literal todo el carrusel»).
-- Es UN mensaje con varias imágenes que se deslizan: un aviso, un borrado y una de las veinte del día.
ALTER TABLE public.group_messages ADD COLUMN IF NOT EXISTS pages smallint NOT NULL DEFAULT 1;
ALTER TABLE public.group_message_images ADD COLUMN IF NOT EXISTS page smallint NOT NULL DEFAULT 0;
ALTER TABLE public.group_message_images DROP CONSTRAINT IF EXISTS group_message_images_pkey;
ALTER TABLE public.group_message_images ADD CONSTRAINT group_message_images_pkey PRIMARY KEY (message_id, page);

CREATE OR REPLACE FUNCTION public.send_group_images(p_group uuid, p_id uuid, p_images text[], p_ratio real)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me uuid := auth.uid(); v_new boolean; v_count integer := coalesce(array_length(p_images, 1), 0);
BEGIN
  IF v_me IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  IF p_id IS NULL OR NOT public.in_group(p_group) THEN RETURN 'missing'; END IF;
  IF v_count NOT BETWEEN 1 AND 12 OR p_ratio IS NULL OR NOT (p_ratio BETWEEN 0.3 AND 3)
    OR EXISTS (SELECT 1 FROM unnest(p_images) AS x(data) WHERE x.data IS NULL OR length(x.data) > 900000 OR left(x.data, 4) <> '/9j/' OR x.data !~ '^[A-Za-z0-9+/]+=*$') THEN RETURN 'invalid'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(v_me::text, 4));
  INSERT INTO public.group_messages (id, group_id, user_id, kind, body, ratio, pages)
  VALUES (p_id, p_group, v_me, 'image', CASE WHEN v_count > 1 THEN 'Imágenes' ELSE 'Imagen' END, p_ratio, v_count) ON CONFLICT (id) DO NOTHING RETURNING true INTO v_new;
  IF v_new IS NULL THEN RETURN 'sent'; END IF;
  IF (SELECT count(*) FROM public.group_messages g WHERE g.user_id = v_me AND g.kind = 'image' AND g.created_at > now() - interval '1 day') > 20 THEN
    DELETE FROM public.group_messages g WHERE g.id = p_id;
    RETURN 'limit';
  END IF;
  INSERT INTO public.group_message_images (message_id, page, data) SELECT p_id, (x.n - 1)::smallint, x.data FROM unnest(p_images) WITH ORDINALITY AS x(data, n);
  PERFORM public.tell_group(p_group, public.group_name_of(v_me) || CASE WHEN v_count > 1 THEN ' ha enviado imágenes' ELSE ' ha enviado una imagen' END);
  RETURN 'sent';
END $$;

-- Verla: la primera, si no se dice cuál (una app de antes).
DROP FUNCTION IF EXISTS public.group_image(uuid);
CREATE OR REPLACE FUNCTION public.group_image(p_id uuid, p_page integer DEFAULT 0)
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT i.data FROM public.group_message_images i WHERE i.message_id = p_id AND i.page = p_page AND (public.sees_group_message(p_id)
    OR (public.has_role(auth.uid(), 'admin'::public.app_role) AND EXISTS (SELECT 1 FROM public.user_feedback f WHERE f.chat_message = p_id)));
$$;

-- El chat dice además cuántas lleva cada mensaje. Lo demás, igual.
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
  SELECT coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'user_id', s.user_id, 'name', public.group_name_of(s.user_id), 'kind', s.kind, 'body', s.body, 'ratio', s.ratio, 'pages', s.pages,
           'routine', (SELECT jsonb_build_object('author', r.author, 'cover_url', r.cover_url, 'days', r.preview) FROM public.group_message_routines r WHERE r.message_id = s.id), 'at', s.created_at, 'is_me', s.user_id = v_me,
           'cheers', (SELECT count(*) FROM public.group_message_cheers c WHERE c.message_id = s.id), 'cheered', EXISTS (SELECT 1 FROM public.group_message_cheers c WHERE c.message_id = s.id AND c.user_id = v_me))
           ORDER BY s.created_at, s.id), '[]'::jsonb), (SELECT count(*) > 50 FROM page), max(s.created_at) INTO v_list, v_more, v_last FROM shown s;
  IF p_before IS NULL AND v_last IS NOT NULL THEN
    UPDATE public.friend_group_members SET read_at = v_last WHERE group_id = p_group AND user_id = v_me AND (read_at IS NULL OR read_at < v_last);
    IF FOUND THEN DELETE FROM public.notifications n WHERE n.user_id = v_me AND n.type = 'group_message' AND n.ref = p_group; END IF;
  END IF;
  RETURN jsonb_build_object('messages', v_list, 'more', v_more, 'muted', v_muted);
END $$;
REVOKE EXECUTE ON FUNCTION public.send_group_images(uuid, uuid, text[], real), public.group_image(uuid, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.send_group_images(uuid, uuid, text[], real), public.group_image(uuid, integer) TO authenticated;
