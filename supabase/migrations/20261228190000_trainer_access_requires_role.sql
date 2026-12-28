-- Un entrenador al que se le quita el rol pierde el acceso a sus clientes al momento, aunque su
-- asignación siga guardada. De esta función cuelgan las políticas de datos, fotos y chat.
CREATE OR REPLACE FUNCTION public.is_trainer_of(_trainer_id uuid, _user_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.trainer_assignments
    WHERE trainer_id = _trainer_id AND user_id = _user_id
  ) AND (
    public.has_role(_trainer_id, 'trainer'::public.app_role)
    OR public.has_role(_trainer_id, 'admin'::public.app_role)
  )
$$;
