-- Mantener despierta la API (12-2026).
-- Medido con Instruments en el iPhone: tras un rato sin uso, la primera apertura de la app esperaba ~1,02 s
-- en cada petición («waiting for server»), aunque la conexión (DNS + TCP + TLS) solo costaba ~34 ms y las
-- mismas consultas, con el servidor despierto, respondían en 70–230 ms. Cada 4 minutos se hace una consulta
-- mínima por la API pública (pasarela → PostgREST → base de datos) para que ese camino no se duerma.
-- Usa la función pública de las fotos de marca (STABLE, solo lectura, también sin sesión) y la clave
-- publicable, que ya va en la web y en la app: no expone nada nuevo.

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'keep-api-warm') THEN
    PERFORM cron.unschedule('keep-api-warm');
  END IF;
END
$$;

SELECT cron.schedule(
  'keep-api-warm',
  '*/4 * * * *',
  $cron$
  SELECT net.http_get(
    url := 'https://enebrcdrdnfkyduzyrzm.supabase.co/rest/v1/rpc/get_brand_photos_public',
    headers := jsonb_build_object(
      'apikey', 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImVuZWJyY2RyZG5ma3lkdXp5cnptIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzI5ODIzMjksImV4cCI6MjA4ODU1ODMyOX0.X-E8IIiL4hxkAeE4immBPbcAbi25LuW8yYT0xzWqovU'
    ),
    timeout_milliseconds := 5000
  );
  $cron$
);
