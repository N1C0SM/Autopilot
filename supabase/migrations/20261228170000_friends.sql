-- Amigos: quien comparte su código acepta que el otro vea dos cosas, y nada más: si ha entrenado esta semana
-- y la racha de semanas juntos. Las tablas no se leen ni se escriben directamente: todo pasa por funciones.

CREATE TABLE IF NOT EXISTS public.friend_codes (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  code text NOT NULL UNIQUE
);

CREATE TABLE IF NOT EXISTS public.friendships (
  user_a uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  user_b uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_a, user_b),
  CHECK (user_a < user_b)
);
CREATE INDEX IF NOT EXISTS friendships_user_b_idx ON public.friendships (user_b);

ALTER TABLE public.friend_codes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.friendships ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.friend_codes, public.friendships FROM anon, authenticated;

-- Código propio (se crea la primera vez).
CREATE OR REPLACE FUNCTION public.get_friend_code()
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_code text;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  INSERT INTO public.friend_codes (user_id, code)
  VALUES (auth.uid(), upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 10)))
  ON CONFLICT (user_id) DO NOTHING;
  SELECT code INTO v_code FROM public.friend_codes WHERE user_id = auth.uid();
  RETURN v_code;
END $$;

-- true si el código existe (también si ya erais amigos); false si no. Máximo 50 amigos por persona.
CREATE OR REPLACE FUNCTION public.add_friend(p_code text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_me uuid := auth.uid(); v_friend uuid;
BEGIN
  IF v_me IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  SELECT user_id INTO v_friend FROM public.friend_codes WHERE code = upper(trim(p_code));
  IF v_friend IS NULL OR v_friend = v_me THEN RETURN false; END IF;
  IF (SELECT count(*) FROM public.friendships WHERE v_me IN (user_a, user_b)) >= 50
     OR (SELECT count(*) FROM public.friendships WHERE v_friend IN (user_a, user_b)) >= 50 THEN
    RAISE EXCEPTION 'friend limit reached';
  END IF;
  INSERT INTO public.friendships (user_a, user_b)
  VALUES (least(v_me, v_friend), greatest(v_me, v_friend)) ON CONFLICT DO NOTHING;
  RETURN true;
END $$;

-- Quitar a alguien cambia tu código: con el antiguo ya no puede volver a añadirte.
CREATE OR REPLACE FUNCTION public.remove_friend(p_friend uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  DELETE FROM public.friendships
  WHERE user_a = least(auth.uid(), p_friend) AND user_b = greatest(auth.uid(), p_friend);
  IF FOUND THEN DELETE FROM public.friend_codes WHERE user_id = auth.uid(); END IF;
END $$;

-- El nombre respeta «Nombre público»: apagado, solo la inicial. `p_today` es la fecha local del usuario, acotada
-- a un día de la del servidor. La racha juntos cuenta semanas seguidas en las que entrenaron los dos.
CREATE OR REPLACE FUNCTION public.get_friends(p_today date DEFAULT current_date)
RETURNS TABLE (friend_id uuid, name text, trained_this_week boolean, shared_weeks integer)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  WITH week AS (
    SELECT date_trunc('week', least(greatest(p_today, current_date - 1), current_date + 1)::timestamp)::date AS monday
  ), friends AS (
    SELECT CASE WHEN f.user_a = auth.uid() THEN f.user_b ELSE f.user_a END AS id
    FROM public.friendships f WHERE auth.uid() IN (f.user_a, f.user_b)
  ), weeks AS (
    SELECT DISTINCT d.user_id, date_trunc('week', d.completed_at::timestamp)::date AS monday
    FROM public.day_completions d
    WHERE d.completed_at > current_date - 740
      AND (d.user_id = auth.uid() OR d.user_id IN (SELECT id FROM friends))
  ), both_trained AS (
    SELECT f.id, w.monday, row_number() OVER (PARTITION BY f.id ORDER BY w.monday DESC) AS n
    FROM friends f
    JOIN weeks w ON w.user_id = f.id
    JOIN weeks mine ON mine.user_id = auth.uid() AND mine.monday = w.monday
    WHERE w.monday <= (SELECT monday FROM week)
  ), latest AS (
    SELECT id, max(monday) AS monday FROM both_trained GROUP BY id
  ), shared AS (
    -- Semanas consecutivas desde la última juntos, si es esta o la anterior.
    SELECT b.id, count(*)::integer AS total
    FROM both_trained b JOIN latest l ON l.id = b.id
    WHERE l.monday >= (SELECT monday FROM week) - 7
      AND b.monday = l.monday - ((b.n - 1) * 7)::integer
    GROUP BY b.id
  )
  SELECT f.id,
         CASE WHEN coalesce(trim(p.name), '') = '' THEN 'Amigo'
              WHEN p.name_public THEN split_part(trim(p.name), ' ', 1)
              ELSE upper(left(trim(p.name), 1)) || '.' END,
         EXISTS (SELECT 1 FROM weeks w WHERE w.user_id = f.id AND w.monday = (SELECT monday FROM week)),
         coalesce(s.total, 0)
  FROM friends f
  LEFT JOIN public.profiles p ON p.user_id = f.id
  LEFT JOIN shared s ON s.id = f.id
  ORDER BY 4 DESC, 2;
$$;

REVOKE EXECUTE ON FUNCTION public.get_friend_code(), public.add_friend(text), public.remove_friend(uuid), public.get_friends(date) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_friend_code(), public.add_friend(text), public.remove_friend(uuid), public.get_friends(date) TO authenticated;
