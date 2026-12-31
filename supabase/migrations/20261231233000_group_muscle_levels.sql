-- Comparar los músculos con todo el grupo (decisión del dueño, 31-12-2026): el nivel por músculo (0 Bronce … 4 Diamante) de quien está
-- dentro, y solo para quien también lo está. Ni kilos, ni ejercicios, ni fechas. Con una invitación sin aceptar no se ve nada.
CREATE OR REPLACE FUNCTION public.group_muscle_levels(p_group uuid)
RETURNS TABLE (user_id uuid, levels jsonb) LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT m.user_id, coalesce(c.muscle_levels, '{}'::jsonb)
  FROM public.friend_group_members m LEFT JOIN public.friend_codes c ON c.user_id = m.user_id
  WHERE m.group_id = p_group AND m.joined_at IS NOT NULL AND EXISTS (
    SELECT 1 FROM public.friend_group_members me WHERE me.group_id = p_group AND me.user_id = auth.uid() AND me.joined_at IS NOT NULL);
$$;
REVOKE EXECUTE ON FUNCTION public.group_muscle_levels(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.group_muscle_levels(uuid) TO authenticated;
