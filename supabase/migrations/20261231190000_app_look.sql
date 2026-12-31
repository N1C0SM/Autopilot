-- Admin → Iconos y fotos: el icono predeterminado, los iconos y las fotos de perfil que se pueden elegir.
CREATE TABLE IF NOT EXISTS public.app_look (
  id boolean PRIMARY KEY DEFAULT true CHECK (id),
  config jsonb NOT NULL DEFAULT '{}'::jsonb,
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.app_look ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.app_look FROM anon;
GRANT SELECT, INSERT, UPDATE ON public.app_look TO authenticated;
DROP POLICY IF EXISTS "La lee quien tiene cuenta" ON public.app_look;
CREATE POLICY "La lee quien tiene cuenta" ON public.app_look FOR SELECT TO authenticated USING (true);
DROP POLICY IF EXISTS "Solo admins la cambian" ON public.app_look;
CREATE POLICY "Solo admins la cambian" ON public.app_look FOR ALL TO authenticated
  USING (public.has_role(auth.uid(), 'admin'::public.app_role)) WITH CHECK (public.has_role(auth.uid(), 'admin'::public.app_role));

-- Las fotos que pone el admin tampoco son personales: los amigos las ven siempre, como los dibujos.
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
           coalesce(p.avatar_public, false) OR coalesce(p.avatar_url, '') ~ '[?&]m=(autopilot|pantera|tortuga|duo)$'
             OR coalesce(p.avatar_url, '') LIKE '%/storage/v1/object/public/site-assets/avatars/%' AS shown
    FROM people pe JOIN public.profiles p ON p.user_id = pe.id
  )
  SELECT f.id, CASE WHEN f.named OR f.id = auth.uid() THEN f.name END,
         CASE WHEN f.shown OR f.id = auth.uid() THEN f.url END,
         f.id = auth.uid(), f.named AND (f.shown OR f.url IS NULL)
  FROM faces f;
$$;
REVOKE EXECUTE ON FUNCTION public.get_friend_faces() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_friend_faces() TO authenticated;
