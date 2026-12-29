-- Comparar músculos entre amigos (decisión del dueño, 29-12-2026): cada uno publica su nivel por músculo (0 Bronce … 4 Diamante)
-- y solo sus amigos lo leen. Ni kilos, ni ejercicios, ni fechas. La tabla sigue sin leerse directamente.
ALTER TABLE public.friend_codes ADD COLUMN IF NOT EXISTS muscle_levels jsonb NOT NULL DEFAULT '{}'::jsonb;

CREATE OR REPLACE FUNCTION public.set_my_muscle_levels(p_levels jsonb)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_clean jsonb;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  IF jsonb_typeof(p_levels) IS DISTINCT FROM 'object' OR pg_column_size(p_levels) > 4000 THEN RAISE EXCEPTION 'invalid levels'; END IF;
  -- Solo nombres cortos con un nivel de 0 a 4; lo demás se descarta.
  SELECT coalesce(jsonb_object_agg(l.key, l.value), '{}'::jsonb) INTO v_clean
  FROM (SELECT e.key, e.value FROM jsonb_each(p_levels) e
        WHERE length(e.key) <= 24 AND jsonb_typeof(e.value) = 'number' AND e.value::text IN ('0', '1', '2', '3', '4') LIMIT 30) l;
  UPDATE public.friend_codes SET muscle_levels = v_clean WHERE user_id = auth.uid();
END $$;

-- Los niveles de un amigo; null si no lo sois.
CREATE OR REPLACE FUNCTION public.get_friend_muscle_levels(p_friend uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT c.muscle_levels FROM public.friend_codes c
  WHERE c.user_id = p_friend AND auth.uid() IS NOT NULL AND EXISTS (
    SELECT 1 FROM public.friendships f
    WHERE f.user_a = least(auth.uid(), p_friend) AND f.user_b = greatest(auth.uid(), p_friend));
$$;

REVOKE EXECUTE ON FUNCTION public.set_my_muscle_levels(jsonb), public.get_friend_muscle_levels(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_my_muscle_levels(jsonb), public.get_friend_muscle_levels(uuid) TO authenticated;
