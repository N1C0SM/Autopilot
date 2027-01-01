CREATE OR REPLACE FUNCTION public.workout_session_name(_user uuid, _label text)
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT left(coalesce(
    (SELECT coalesce(nullif(btrim(d->>'day_title'), ''), nullif(btrim(split_part(CASE WHEN d->>'type' = 'gimnasio' THEN d->>'routine_name' ELSE d->>'sport' END, ' · ', 1)), '')) FROM public.training_plan p, jsonb_array_elements(CASE WHEN jsonb_typeof(p.workouts_json) = 'array' THEN p.workouts_json ELSE '[]'::jsonb END) d
      WHERE p.user_id = _user AND d->>'day' = _label LIMIT 1),
    CASE WHEN lower(btrim(_label)) ~ '^(lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado|domingo|libre|d[ií]a [0-9]+)' THEN '' ELSE btrim(regexp_replace(_label, '^.* · ', '')) END, ''), 60);
$$;