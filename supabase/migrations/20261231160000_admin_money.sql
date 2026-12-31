-- Dinero (Admin → Dinero, 31-12-2026): precio, impuestos, comisión y gastos que el dueño edita. Una sola fila y solo para admins.
CREATE TABLE IF NOT EXISTS public.admin_money (
  id boolean PRIMARY KEY DEFAULT true CHECK (id),
  config jsonb NOT NULL DEFAULT '{}'::jsonb,
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.admin_money ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.admin_money FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON public.admin_money TO authenticated;
DROP POLICY IF EXISTS "Solo admins" ON public.admin_money;
CREATE POLICY "Solo admins" ON public.admin_money FOR ALL TO authenticated
  USING (public.has_role(auth.uid(), 'admin'::public.app_role))
  WITH CHECK (public.has_role(auth.uid(), 'admin'::public.app_role));
