-- El Roadmap dice la verdad (decisión del dueño, 31-12-2026): si la versión actual está lista para lanzar se comprueba, no se marca.
-- Cuando se cumple todo, un aviso a los admin, una sola vez; si algo deja de cumplirse, volverá a avisar al recuperarse.
CREATE TABLE IF NOT EXISTS public.launch_state (
  version_id text PRIMARY KEY,
  apple_ok boolean NOT NULL DEFAULT false,
  notified_at timestamptz,
  checked_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.launch_state ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.launch_state FROM anon, authenticated;

-- `p_apple`: si el iPhone encuentra Plus en la App Store (nulo desde la web, que no puede saberlo: vale lo último).
CREATE OR REPLACE FUNCTION public.check_launch(p_apple boolean DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  _version text; _apple boolean; _notified timestamptz; _live boolean; _people integer; _left integer; _next text; _checks jsonb; _ready boolean;
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_role(auth.uid(), 'admin'::public.app_role) THEN RAISE EXCEPTION 'not_allowed'; END IF;
  SELECT v.id::text INTO _version FROM public.roadmap_versions v WHERE v.is_current LIMIT 1;
  IF _version IS NULL THEN RETURN NULL; END IF;
  INSERT INTO public.launch_state AS s (version_id, apple_ok) VALUES (_version, coalesce(p_apple, false))
  ON CONFLICT (version_id) DO UPDATE SET apple_ok = coalesce(p_apple, s.apple_ok), checked_at = now()
  RETURNING s.apple_ok, s.notified_at INTO _apple, _notified;
  SELECT coalesce(bool_or(s.payment_mode = 'live'), false) INTO _live FROM public.settings s;
  -- Gente de verdad: ni admins ni cuentas de prueba, con tres días entrenados o más en el último mes.
  SELECT count(*) INTO _people FROM (
    SELECT d.user_id FROM public.day_completions d
    WHERE d.completed_at > current_date - 30
      AND NOT EXISTS (SELECT 1 FROM public.user_roles r WHERE r.user_id = d.user_id AND r.role = 'admin'::public.app_role)
      AND NOT EXISTS (SELECT 1 FROM public.metrics_excluded_users m WHERE m.user_id = d.user_id)
    GROUP BY d.user_id HAVING count(DISTINCT d.completed_at) >= 3) p;
  -- Las dos tareas que el código no puede demostrar las responden estas comprobaciones.
  UPDATE public.roadmap_items i SET status = CASE WHEN x.ok THEN 'done' ELSE 'pending' END, evidence = CASE WHEN x.ok THEN x.proof ELSE '' END, updated_at = now()
  FROM (VALUES ('Suscripción Plus y cuenta gratuita', _live AND _apple, 'Comprobado · Se puede pagar Plus en la web y en la App Store'),
               ('Estabilidad para publicación oficial', _people >= 5, 'Comprobado · ' || _people || ' personas entrenan con la app')) x(title, ok, proof)
  WHERE i.version_id::text = _version AND i.title = x.title AND (i.status <> 'done') = x.ok AND i.evidence NOT LIKE 'Confirmado por ti%';
  SELECT count(*), min(i.title) INTO _left, _next FROM public.roadmap_items i
  WHERE i.version_id::text = _version AND i.status <> 'done' AND i.title NOT IN ('Suscripción Plus y cuenta gratuita', 'Estabilidad para publicación oficial');
  _checks := jsonb_build_array(
    jsonb_build_object('id', 'scope', 'title', 'Todo lo de la versión, hecho', 'ok', _left = 0,
      'detail', CASE WHEN _left = 0 THEN 'No falta ninguna función' WHEN _left = 1 THEN 'Falta: ' || _next ELSE 'Faltan ' || _left || '. La primera: ' || _next END),
    jsonb_build_object('id', 'web', 'title', 'Cobro real en la web', 'ok', _live,
      'detail', CASE WHEN _live THEN 'Los pagos están en modo real' ELSE 'Los pagos siguen en modo prueba' END),
    jsonb_build_object('id', 'apple', 'title', 'Plus a la venta en la App Store', 'ok', _apple,
      'detail', CASE WHEN _apple THEN 'El iPhone encuentra el producto' ELSE 'Falta crear el producto en App Store Connect' END),
    jsonb_build_object('id', 'people', 'title', 'Probada por gente de verdad', 'ok', _people >= 5,
      'detail', least(_people, 5) || ' de 5 personas han entrenado 3 días o más este mes'));
  _ready := _left = 0 AND _live AND _apple AND _people >= 5;
  IF _ready AND _notified IS NULL THEN
    UPDATE public.launch_state SET notified_at = now() WHERE version_id = _version;
    INSERT INTO public.notifications (user_id, type, title, message)
    SELECT DISTINCT r.user_id, 'launch_ready', 'La versión ' || _version || ' está lista para lanzar', 'Todo está comprobado. No le añadas nada más: publícala.'
    FROM public.user_roles r WHERE r.role = 'admin'::public.app_role;
  ELSIF NOT _ready AND _notified IS NOT NULL THEN
    UPDATE public.launch_state SET notified_at = NULL WHERE version_id = _version;
  END IF;
  RETURN jsonb_build_object('version', _version, 'ready', _ready, 'checks', _checks);
END;
$$;
REVOKE EXECUTE ON FUNCTION public.check_launch(boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.check_launch(boolean) TO authenticated;
