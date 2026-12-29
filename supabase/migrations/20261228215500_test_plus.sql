-- 1) El Plus que se da desde Admin se guarda con source = 'manual', pero la tabla no lo admitía: no quedaba registrado y
--    la siguiente comprobación con Stripe devolvía la cuenta a Free.
ALTER TABLE public.entitlements DROP CONSTRAINT IF EXISTS entitlements_source_check;
ALTER TABLE public.entitlements ADD CONSTRAINT entitlements_source_check
  CHECK (source IN ('stripe','apple','google','admin','promo','other','manual'));

-- 2) Plus de prueba al momento desde la app en desarrollo, sin pasarela: siete días, como la prueba de verdad.
--    Solo con el pago en modo prueba (Admin → Pagos); con el pago real devuelve false y no toca nada.
CREATE OR REPLACE FUNCTION public.activate_test_plus()
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_until timestamptz := now() + interval '7 days';
  v_claims text := current_setting('request.jwt.claims', true);
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.settings s WHERE s.payment_mode = 'test' AND NOT coalesce(s.free_campaign, false)) THEN RETURN false; END IF;
  -- Quien ya tiene un plan en vigor se queda como está.
  IF public.has_active_nutrition_access(v_uid) THEN RETURN true; END IF;
  -- `protect_billing_fields` solo deja cambiar estos campos al servicio de pagos: aquí actúa la función, no el usuario.
  PERFORM set_config('request.jwt.claims', '{"role":"service_role"}', true);
  UPDATE public.profiles SET payment_status = 'paid', subscription_tier = 'training',
    subscription_status = 'trialing', subscription_end = v_until WHERE user_id = v_uid;
  PERFORM set_config('request.jwt.claims', coalesce(v_claims, ''), true);
  INSERT INTO public.entitlements (user_id, plan, source, status, expires_at)
  VALUES (v_uid, 'plus', 'manual', 'trialing', v_until)
  ON CONFLICT (user_id, plan, source) DO UPDATE SET status = 'trialing', expires_at = excluded.expires_at;
  RETURN true;
END $$;

-- Lo quita ya (no hay pago que cancelar). Devuelve false si la cuenta no tiene un Plus de prueba.
CREATE OR REPLACE FUNCTION public.cancel_test_plus()
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_claims text := current_setting('request.jwt.claims', true);
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'not authenticated'; END IF;
  UPDATE public.entitlements SET status = 'canceled'
    WHERE user_id = v_uid AND source = 'manual' AND status = 'trialing';
  IF NOT FOUND THEN RETURN false; END IF;
  PERFORM set_config('request.jwt.claims', '{"role":"service_role"}', true);
  UPDATE public.profiles SET payment_status = 'unpaid', subscription_tier = 'free',
    subscription_status = 'inactive', subscription_end = NULL WHERE user_id = v_uid;
  PERFORM set_config('request.jwt.claims', coalesce(v_claims, ''), true);
  RETURN true;
END $$;

REVOKE ALL ON FUNCTION public.activate_test_plus(), public.cancel_test_plus() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.activate_test_plus(), public.cancel_test_plus() TO authenticated;
