-- El nombre completo y la cara de tus amigos al compararte (decisión del dueño, 29-12-2026). Respeta lo que cada uno
-- enseña (`name_public`, `avatar_public`): apagado, no sale (queda la inicial de `get_friends`); los dibujos de Autopilot (`&m=`) no son fotos personales y salen siempre.
-- Lo tuyo va siempre, y `visible` dice si los demás ven tu nombre y tu foto.
CREATE OR REPLACE FUNCTION public.get_friend_faces()
RETURNS TABLE (friend_id uuid, name text, avatar_url text, is_me boolean, visible boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  WITH people AS (
    SELECT auth.uid() AS id WHERE auth.uid() IS NOT NULL
    UNION
    SELECT CASE WHEN f.user_a = auth.uid() THEN f.user_b ELSE f.user_a END
    FROM public.friendships f WHERE auth.uid() IN (f.user_a, f.user_b)
  ), faces AS (
    SELECT pe.id, nullif(trim(p.name), '') AS name, coalesce(p.name_public, false) AS named, nullif(p.avatar_url, '') AS url,
           coalesce(p.avatar_public, false) OR coalesce(p.avatar_url, '') ~ '[?&]m=(autopilot|pantera|tortuga|duo)$' AS shown
    FROM people pe JOIN public.profiles p ON p.user_id = pe.id
  )
  SELECT f.id, CASE WHEN f.named OR f.id = auth.uid() THEN f.name END,
         CASE WHEN f.shown OR f.id = auth.uid() THEN f.url END,
         f.id = auth.uid(), f.named AND (f.shown OR f.url IS NULL)
  FROM faces f;
$$;

REVOKE EXECUTE ON FUNCTION public.get_friend_faces() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_friend_faces() TO authenticated;
