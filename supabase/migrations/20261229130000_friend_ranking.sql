-- Ranking de la semana entre amigos (decisión del dueño, 29-12-2026): cada amigo ve cuántos días ha entrenado el otro
-- desde el lunes. Ni kilos, ni ejercicios, ni fechas. Mismas reglas de nombre y de fecha que `get_friends`.
CREATE OR REPLACE FUNCTION public.get_friend_ranking(p_today date DEFAULT current_date)
RETURNS TABLE (user_id uuid, name text, workouts integer, is_me boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  WITH day AS (
    SELECT least(greatest(p_today, current_date - 1), current_date + 1) AS today
  ), people AS (
    SELECT auth.uid() AS id WHERE auth.uid() IS NOT NULL
    UNION
    SELECT CASE WHEN f.user_a = auth.uid() THEN f.user_b ELSE f.user_a END
    FROM public.friendships f WHERE auth.uid() IN (f.user_a, f.user_b)
  ), done AS (
    -- Días distintos: dos sesiones el mismo día cuentan una vez.
    SELECT d.user_id AS id, count(DISTINCT d.completed_at)::integer AS total
    FROM public.day_completions d, day
    WHERE d.user_id IN (SELECT id FROM people)
      AND d.completed_at >= date_trunc('week', day.today::timestamp)::date AND d.completed_at <= day.today
    GROUP BY d.user_id
  )
  SELECT p.id,
         CASE WHEN coalesce(trim(pr.name), '') = '' THEN 'Amigo'
              WHEN pr.name_public OR p.id = auth.uid() THEN split_part(trim(pr.name), ' ', 1)
              ELSE upper(left(trim(pr.name), 1)) || '.' END,
         coalesce(d.total, 0), p.id = auth.uid()
  FROM people p
  LEFT JOIN public.profiles pr ON pr.user_id = p.id
  LEFT JOIN done d ON d.id = p.id
  ORDER BY 3 DESC, 4 DESC, 2;
$$;

REVOKE EXECUTE ON FUNCTION public.get_friend_ranking(date) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_friend_ranking(date) TO authenticated;
