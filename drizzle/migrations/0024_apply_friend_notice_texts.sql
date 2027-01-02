-- Amigos ya no está en el perfil (01-01-2027): los avisos de solicitud y de invitación dicen dónde se aceptan de verdad.
-- Solo cambia esa frase; el resto de cada función se queda como está.
DO $$
DECLARE f record;
BEGIN
  FOR f IN SELECT p.oid FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.prokind = 'f' AND p.prosrc LIKE '%Acéptalo en tu perfil, en Amigos%' LOOP
    EXECUTE replace(replace(pg_get_functiondef(f.oid), 'Acéptalo en tu perfil, en Amigos, y entrenáis en el mismo ranking.', 'Acéptalo en Amigos, arriba.'),
      'Acéptalo en tu perfil, en Amigos.', 'Acéptalo en Amigos, arriba.');
  END LOOP;
END $$;
