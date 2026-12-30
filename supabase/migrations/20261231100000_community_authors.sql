-- Publicar tus rutinas en la Comunidad, con su autor a la vista.
-- Las de un admin salen al momento; las demás esperan en Admin → Rutinas → «Por revisar».
-- Nunca se publican los kilos: la función rehace los días solo con lo que se puede ver.
ALTER TABLE public.routine_templates ADD COLUMN IF NOT EXISTS author_name text;
ALTER TABLE public.routine_templates ADD COLUMN IF NOT EXISTS in_review boolean NOT NULL DEFAULT false;

-- Quién la publicó y desde qué rutina suya: solo lo ve esa persona (y el admin).
CREATE TABLE IF NOT EXISTS public.routine_template_authors (
  template_id uuid PRIMARY KEY REFERENCES public.routine_templates(id) ON DELETE CASCADE,
  author_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  source_id text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (author_id, source_id)
);
ALTER TABLE public.routine_template_authors ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.routine_template_authors FROM anon, authenticated;
GRANT SELECT ON public.routine_template_authors TO authenticated;
GRANT ALL ON public.routine_template_authors TO service_role;
DROP POLICY IF EXISTS routine_template_authors_read ON public.routine_template_authors;
CREATE POLICY routine_template_authors_read ON public.routine_template_authors
  FOR SELECT TO authenticated USING (author_id = auth.uid() OR public.has_role(auth.uid(), 'admin'::public.app_role));

-- Al borrar la cuenta se van también sus rutinas publicadas.
CREATE OR REPLACE FUNCTION public.drop_template_of_author()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  DELETE FROM public.routine_templates WHERE id = OLD.template_id;
  RETURN OLD;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.drop_template_of_author() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS drop_template_of_author ON public.routine_template_authors;
CREATE TRIGGER drop_template_of_author AFTER DELETE ON public.routine_template_authors
  FOR EACH ROW EXECUTE FUNCTION public.drop_template_of_author();

-- Tu nombre de autor y cuáles tienes publicadas o en revisión.
CREATE OR REPLACE FUNCTION public.my_community_routines()
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT CASE WHEN auth.uid() IS NULL THEN NULL ELSE jsonb_build_object(
    'author', (SELECT nullif(trim(p.name), '') FROM public.profiles p WHERE p.user_id = auth.uid() LIMIT 1),
    'direct', public.has_role(auth.uid(), 'admin'::public.app_role),
    'routines', coalesce((
      SELECT jsonb_object_agg(a.source_id, CASE WHEN t.is_public THEN 'public' WHEN t.in_review THEN 'review' ELSE 'draft' END)
      FROM public.routine_template_authors a JOIN public.routine_templates t ON t.id = a.template_id
      WHERE a.author_id = auth.uid()), '{}'::jsonb)) END;
$$;
REVOKE EXECUTE ON FUNCTION public.my_community_routines() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.my_community_routines() TO authenticated;

-- Publica (o pone al día) una rutina tuya. Devuelve «public» o «review».
CREATE OR REPLACE FUNCTION public.publish_routine(_source text, _name text, _days jsonb, _cover text DEFAULT NULL)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  _me uuid := auth.uid();
  _author text;
  _direct boolean;
  _clean jsonb;
  _id uuid;
BEGIN
  IF _me IS NULL THEN RAISE EXCEPTION 'not_authenticated'; END IF;
  _name := left(trim(coalesce(_name, '')), 60);
  IF length(_name) < 2 OR coalesce(trim(_source), '') = '' OR length(_source) > 100 THEN RAISE EXCEPTION 'invalid_routine'; END IF;
  IF jsonb_typeof(_days) IS DISTINCT FROM 'array' OR pg_column_size(_days) > 200000 THEN RAISE EXCEPTION 'invalid_routine'; END IF;
  IF jsonb_array_length(_days) NOT BETWEEN 1 AND 7 THEN RAISE EXCEPTION 'invalid_routine'; END IF;
  IF EXISTS (SELECT 1 FROM jsonb_array_elements(_days) d
             WHERE jsonb_typeof(d->'exercises') IS DISTINCT FROM 'array' OR d->'exercises' = '[]'::jsonb) THEN
    RAISE EXCEPTION 'invalid_routine';
  END IF;

  SELECT left(nullif(trim(p.name), ''), 60) INTO _author FROM public.profiles p WHERE p.user_id = _me LIMIT 1;
  IF _author IS NULL THEN RAISE EXCEPTION 'name_required'; END IF;
  _direct := public.has_role(_me, 'admin'::public.app_role);

  -- Solo una foto de su propia carpeta.
  IF _cover IS NOT NULL AND (_cover !~ '^https://' OR position('/avatars/' || _me::text || '/' IN _cover) = 0) THEN _cover := NULL; END IF;

  SELECT jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
    'day', left(d->>'day', 20), 'type', 'gimnasio', 'custom', true, 'routine_name', _name,
    'day_title', left(nullif(trim(d->>'day_title'), ''), 60), 'muscle_focus', coalesce(left(d->>'muscle_focus', 200), ''),
    'exercises', (
      SELECT jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
        'exercise_id', left(coalesce(e->>'exercise_id', ''), 100), 'name', left(e->>'name', 120), 'series', e->'series',
        'reps', left(coalesce(e->>'reps', '10'), 20), 'weight', '0', 'rest', left(coalesce(e->>'rest', '90s'), 20),
        'muscle_group', left(e->>'muscle_group', 60), 'image_url', left(e->>'image_url', 600), 'video_url', left(e->>'video_url', 600),
        'tracking_mode', left(e->>'tracking_mode', 40), 'exercise_type', left(e->>'exercise_type', 40),
        'superset', e->'superset', 'set_kinds', e->'set_kinds')) ORDER BY eo)
      FROM jsonb_array_elements(d->'exercises') WITH ORDINALITY AS x(e, eo)))) ORDER BY o)
  INTO _clean FROM jsonb_array_elements(_days) WITH ORDINALITY AS y(d, o);

  -- Una publicación por rutina, aunque se pulse dos veces.
  PERFORM pg_advisory_xact_lock(hashtextextended(_me::text, 0));
  SELECT a.template_id INTO _id FROM public.routine_template_authors a WHERE a.author_id = _me AND a.source_id = _source;
  IF _id IS NULL THEN
    IF NOT _direct AND (SELECT count(*) FROM public.routine_template_authors a WHERE a.author_id = _me) >= 10 THEN RAISE EXCEPTION 'too_many'; END IF;
    INSERT INTO public.routine_templates (name, days, cover_url, author_name, is_public, in_review)
    VALUES (_name, _clean, _cover, _author, _direct, NOT _direct) RETURNING id INTO _id;
    INSERT INTO public.routine_template_authors (template_id, author_id, source_id) VALUES (_id, _me, _source);
  ELSE
    UPDATE public.routine_templates SET name = _name, days = _clean, cover_url = _cover, author_name = _author, is_public = _direct, in_review = NOT _direct
    WHERE id = _id;
  END IF;
  RETURN CASE WHEN _direct THEN 'public' ELSE 'review' END;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.publish_routine(text, text, jsonb, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.publish_routine(text, text, jsonb, text) TO authenticated;

-- La quita de la Comunidad; quien ya la guardó la conserva.
CREATE OR REPLACE FUNCTION public.unpublish_routine(_source text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  DELETE FROM public.routine_templates t USING public.routine_template_authors a
  WHERE a.template_id = t.id AND a.author_id = auth.uid() AND a.source_id = _source;
  RETURN FOUND;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.unpublish_routine(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.unpublish_routine(text) TO authenticated;
