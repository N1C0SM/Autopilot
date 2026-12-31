-- Revisar una rutina de la Comunidad con su porqué (decisión del dueño, 31-12-2026): quien la envió recibe un aviso con lo que
-- escribe el admin, y cada admin recibe otro cuando llega una nueva por revisar.
ALTER TABLE public.routine_templates ADD COLUMN IF NOT EXISTS review_note text;

CREATE OR REPLACE FUNCTION public.review_routine(_id uuid, _accept boolean, _note text DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  _author uuid;
  _name text;
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_role(auth.uid(), 'admin'::public.app_role) THEN RAISE EXCEPTION 'not_allowed'; END IF;
  _note := left(nullif(trim(_note), ''), 400);
  -- Un «no» siempre lleva su porqué.
  IF NOT _accept AND _note IS NULL THEN RAISE EXCEPTION 'note_required'; END IF;
  UPDATE public.routine_templates SET is_public = _accept, in_review = false, review_note = _note
  WHERE id = _id AND in_review RETURNING name INTO _name;
  IF NOT FOUND THEN RAISE EXCEPTION 'not_in_review'; END IF;
  SELECT a.author_id INTO _author FROM public.routine_template_authors a WHERE a.template_id = _id;
  IF _author IS NOT NULL THEN
    INSERT INTO public.notifications (user_id, type, title, message) VALUES (_author, 'routine_review',
      CASE WHEN _accept THEN 'Tu rutina «' || _name || '» ya está en Comunidad' ELSE 'Tu rutina «' || _name || '» no se ha publicado' END,
      CASE WHEN _accept THEN coalesce(_note, 'Cualquiera puede verla y guardarla, con tu nombre.') ELSE _note || ' Cámbialo y vuelve a enviarla cuando quieras.' END);
  END IF;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.review_routine(uuid, boolean, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.review_routine(uuid, boolean, text) TO authenticated;

-- Al llegar una por revisar, un aviso a cada admin.
CREATE OR REPLACE FUNCTION public.notify_routine_pending()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  INSERT INTO public.notifications (user_id, type, title, message)
  SELECT DISTINCT r.user_id, 'routine_pending', 'Rutina por revisar', '«' || NEW.name || '», de ' || coalesce(NEW.author_name, 'alguien') || '. La tienes en Admin → Rutinas.'
  FROM public.user_roles r WHERE r.role = 'admin'::public.app_role;
  RETURN NULL;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.notify_routine_pending() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS notify_routine_pending_new ON public.routine_templates;
CREATE TRIGGER notify_routine_pending_new AFTER INSERT ON public.routine_templates
  FOR EACH ROW WHEN (NEW.in_review) EXECUTE FUNCTION public.notify_routine_pending();
DROP TRIGGER IF EXISTS notify_routine_pending_again ON public.routine_templates;
CREATE TRIGGER notify_routine_pending_again AFTER UPDATE ON public.routine_templates
  FOR EACH ROW WHEN (NEW.in_review AND NOT OLD.in_review) EXECUTE FUNCTION public.notify_routine_pending();
