-- «Compartida por Ana» en tus rutinas (dueño, 02-01-2027): la que guardas de un chat de grupo, la que te pasa un amigo o la de un enlace dicen quién te la pasó.
-- Quien la pasó sigue viendo «Con Diego» solo con sus amigos. `received`: te la pasaron a ti.
DROP FUNCTION IF EXISTS public.my_routine_friends();
CREATE FUNCTION public.my_routine_friends()
RETURNS TABLE (routine_key text, friend_id uuid, friend_name text, accepted boolean, received boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT s.from_key, s.to_user, CASE WHEN coalesce(trim(p.name), '') = '' THEN 'un amigo' WHEN p.name_public THEN split_part(trim(p.name), ' ', 1) ELSE upper(left(trim(p.name), 1)) || '.' END, bool_or(s.accepted), false
  FROM public.routine_shares s
  JOIN public.friendships f ON f.user_a = least(s.from_user, s.to_user) AND f.user_b = greatest(s.from_user, s.to_user)
  LEFT JOIN public.profiles p ON p.user_id = s.to_user
  WHERE s.from_user = auth.uid() AND s.from_key IS NOT NULL GROUP BY 1, 2, 3
  UNION ALL
  SELECT s.to_key, s.from_user, public.group_name_of(s.from_user), true, true
  FROM public.routine_shares s WHERE s.to_user = auth.uid() AND s.accepted AND s.to_key IS NOT NULL AND NOT public.are_blocked(s.to_user, s.from_user) GROUP BY 1, 2, 3
  ORDER BY 3;
$$;
-- Ya está en tus rutinas con la clave `p_key`: desde ahora dice quién la pasó al grupo.
CREATE OR REPLACE FUNCTION public.keep_group_routine(p_id uuid, p_key text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me uuid := auth.uid();
BEGIN
  IF v_me IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  IF coalesce(btrim(p_key), '') = '' THEN RETURN false; END IF;
  INSERT INTO public.routine_shares (from_user, to_user, name, days, cover_url, print, accepted, to_key, by_link)
  SELECT g.user_id, v_me, r.name, r.days, r.cover_url, r.print, true, left(p_key, 100), true
  FROM public.group_message_routines r JOIN public.group_messages g ON g.id = r.message_id
  WHERE r.message_id = p_id AND g.user_id <> v_me AND public.sees_group_message(p_id)
  ON CONFLICT (from_user, to_user, print) DO UPDATE SET accepted = true, to_key = excluded.to_key;
  RETURN FOUND;
END $$;
REVOKE EXECUTE ON FUNCTION public.my_routine_friends(), public.keep_group_routine(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.my_routine_friends(), public.keep_group_routine(uuid, text) TO authenticated;
