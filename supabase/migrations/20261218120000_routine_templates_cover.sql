-- Portada propia de cada rutina de la comunidad (antes se usaba la foto del primer ejercicio).
-- La sube el admin desde la app (Entreno → Comunidad → Editar); vive en `site-assets/routine-covers/`.
ALTER TABLE public.routine_templates ADD COLUMN IF NOT EXISTS cover_url text;
