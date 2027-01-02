-- «Eliminar para todos» sin dejar rastro (dueño, 02-01-2027: «lo de WhatsApp… pero que no deje rastro, full privacidad»).
-- Al borrarse un mensaje (por quien lo escribió, por quien administra el grupo o con su cuenta) se va también lo que los avisos decían de él.
-- Un mensaje puede llevar varias imágenes que se deslizan (`20270102060000_group_carousel.sql`).
ALTER TABLE public.group_messages ADD COLUMN IF NOT EXISTS pages smallint NOT NULL DEFAULT 1;
CREATE OR REPLACE FUNCTION public.forget_group_messages()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE r record; v_line text;
BEGIN
  -- «Te anima», «ha guardado tu rutina «…»»: hablaban del mensaje.
  DELETE FROM public.notifications n USING gone WHERE n.type = 'group_cheer' AND n.ref = gone.id;
  -- El aviso del grupo dice lo último que se dijo. Leído, sobra; sin leer, pasa a lo último que queda por leer o desaparece.
  DELETE FROM public.notifications n WHERE n.type = 'group_message' AND n.read AND n.ref IN (SELECT g.group_id FROM gone g WHERE g.kind IN ('text', 'image', 'routine'));
  FOR r IN SELECT n.id, n.ref, n.user_id, n.message, m.joined_at, m.read_at
    FROM public.notifications n LEFT JOIN public.friend_group_members m ON m.group_id = n.ref AND m.user_id = n.user_id AND m.joined_at IS NOT NULL
    WHERE n.type = 'group_message' AND n.ref IN (SELECT g.group_id FROM gone g WHERE g.kind IN ('text', 'image', 'routine')) LOOP
    v_line := NULL;
    SELECT CASE x.kind WHEN 'image' THEN public.group_name_of(x.user_id) || CASE WHEN x.pages > 1 THEN ' ha enviado imágenes' ELSE ' ha enviado una imagen' END WHEN 'routine' THEN public.group_name_of(x.user_id) || ' comparte la rutina «' || x.body || '»'
             ELSE left(public.group_name_of(x.user_id) || ': ' || x.body, 140) END INTO v_line
    FROM public.group_messages x WHERE x.group_id = r.ref AND x.user_id <> r.user_id AND x.kind IN ('text', 'image', 'routine') AND x.created_at > greatest(r.joined_at, coalesce(r.read_at, r.joined_at))
      AND NOT public.are_blocked(r.user_id, x.user_id) ORDER BY x.created_at DESC, x.id LIMIT 1;
    IF v_line IS NULL THEN DELETE FROM public.notifications n WHERE n.id = r.id;
    ELSIF v_line IS DISTINCT FROM r.message THEN UPDATE public.notifications n SET message = v_line WHERE n.id = r.id; END IF;
  END LOOP;
  RETURN NULL;
END $$;
DROP TRIGGER IF EXISTS forget_group_messages ON public.group_messages;
CREATE TRIGGER forget_group_messages AFTER DELETE ON public.group_messages REFERENCING OLD TABLE AS gone FOR EACH STATEMENT EXECUTE FUNCTION public.forget_group_messages();

-- De los mensajes antiguos que alguien ya había cargado, cuáles siguen: los borrados se quitan también de su pantalla.
CREATE OR REPLACE FUNCTION public.group_messages_left(p_ids uuid[])
RETURNS uuid[] LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT coalesce(array_agg(x.id), '{}') FROM unnest(p_ids[1:1000]) AS x(id) WHERE public.sees_group_message(x.id);
$$;
REVOKE EXECUTE ON FUNCTION public.forget_group_messages() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.group_messages_left(uuid[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.group_messages_left(uuid[]) TO authenticated;
