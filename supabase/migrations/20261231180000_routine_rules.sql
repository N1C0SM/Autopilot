-- Las reglas de Admin → Reglas mandan también en las rutinas de Comunidad (las de Autopilot y las de cualquiera).
-- La tabla sigue siendo solo del admin: esta función enseña únicamente los límites que se comprueban al publicar.
CREATE OR REPLACE FUNCTION public.get_routine_rules()
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT to_jsonb(t) - ARRAY['id', 'created_at', 'updated_at', 'recovery_hours', 'required_patterns'] FROM public.training_rules t LIMIT 1;
$$;
REVOKE EXECUTE ON FUNCTION public.get_routine_rules() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_routine_rules() TO authenticated;

-- Los programas de la casa, dentro del máximo de 20 series por sesión.
WITH cut(title, exercise, series) AS (VALUES
  ('Push', 'Aperturas en polea', 2), ('Push', 'Extensión de tríceps por encima de la cabeza', 2),
  ('Pull', 'Pájaros en máquina', 2), ('Pull', 'Curl martillo', 2),
  ('Upper', 'Jalón al pecho', 3), ('Upper A', 'Jalón al pecho', 3),
  ('Upper B', 'Pájaros en polea', 2), ('Upper B', 'Curl martillo', 2), ('Upper B', 'Extensión de tríceps por encima de la cabeza', 2),
  ('Hombros y brazos', 'Pájaros en máquina', 2), ('Hombros y brazos', 'Extensión de tríceps por encima de la cabeza', 2)
), fixed AS (
  SELECT t.id, (SELECT jsonb_agg(d.v || jsonb_build_object('exercises', (
      SELECT jsonb_agg(CASE
        WHEN c.series IS NOT NULL THEN e.v || jsonb_build_object('series', c.series)
        -- El martes de Arnold lleva siete ejercicios: el curl martillo baja a 2; el viernes, con seis, se queda en 3.
        WHEN d.v->>'day_title' = 'Hombros y brazos' AND e.v->>'name' = 'Curl martillo' AND jsonb_array_length(d.v->'exercises') = 7 THEN e.v || '{"series": 2}'::jsonb
        ELSE e.v END ORDER BY e.n)
      FROM jsonb_array_elements(d.v->'exercises') WITH ORDINALITY e(v, n)
      LEFT JOIN cut c ON c.title = d.v->>'day_title' AND c.exercise = e.v->>'name'))
    ORDER BY d.n) FROM jsonb_array_elements(t.days::jsonb) WITH ORDINALITY d(v, n)) AS days
  FROM public.routine_templates t WHERE t.id::text LIKE 'a0000001-0000-4000-8000-00000000000%'
)
UPDATE public.routine_templates t SET days = fixed.days FROM fixed WHERE fixed.id = t.id AND fixed.days IS NOT NULL AND t.days::jsonb IS DISTINCT FROM fixed.days;

-- Ninguna sale en Comunidad ni se envía a revisión si se salta las series de Admin → Reglas, venga de donde venga.
CREATE OR REPLACE FUNCTION public.enforce_routine_rules()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  _r public.training_rules;
  _day jsonb;
  _total integer;
BEGIN
  SELECT * INTO _r FROM public.training_rules LIMIT 1;
  IF NOT FOUND THEN RETURN NEW; END IF;
  FOR _day IN SELECT value FROM jsonb_array_elements(NEW.days::jsonb) LOOP
    SELECT coalesce(sum(CASE WHEN e.value->>'series' ~ '^\d{1,3}$' THEN (e.value->>'series')::integer ELSE 0 END), 0) INTO _total
    FROM jsonb_array_elements(coalesce(_day->'exercises', '[]'::jsonb)) e;
    IF _total < _r.min_sets_per_session OR _total > _r.max_sets_per_session THEN RAISE EXCEPTION 'rules_broken'; END IF;
  END LOOP;
  RETURN NEW;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.enforce_routine_rules() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS enforce_routine_rules ON public.routine_templates;
CREATE TRIGGER enforce_routine_rules BEFORE INSERT OR UPDATE ON public.routine_templates
  FOR EACH ROW WHEN (NEW.is_public OR NEW.in_review) EXECUTE FUNCTION public.enforce_routine_rules();
