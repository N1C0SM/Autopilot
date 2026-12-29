import { useEffect, useSyncExternalStore } from "react";
import { useTheme } from "next-themes";
import { supabase } from "@/shared/integrations/supabase/client";
import { figureImage } from "@/shared/lib/bundledFigure";

/**
 * Miniatura y animación de cada ejercicio POR APARIENCIA (12-2026), como `LightMedia.swift`.
 * Viven en `exercise_media`: `source` = 'modo-claro' o 'modo-oscuro'; `kind = 'image'` es la miniatura
 * fija (listas) y `kind = 'loop'` la animación GIF/APNG (ficha y entreno). Sin versión para el modo
 * actual se usa la imagen de siempre (`exercises.image_url`).
 */
export const LIGHT_MEDIA_SOURCE = "modo-claro";
export const DARK_MEDIA_SOURCE = "modo-oscuro";
/**
 * Versión única (imagen transparente + GIF) para las dos apariencias. Se guarda en
 * `exercise_media` con `source = 'transparente'`: su imagen es la miniatura y aquí vive la
 * animación compartida (la de la ficha y, en listas, la que sustituye a la silueta cuando no
 * hay miniatura).
 */
export const PLAIN_MEDIA_SOURCE = "transparente";
export type Appearance = "light" | "dark";
export const MEDIA_SOURCE: Record<Appearance, string> = { light: LIGHT_MEDIA_SOURCE, dark: DARK_MEDIA_SOURCE };

export type LightMediaEntry = { image?: string; loop?: string; fresh?: boolean };
export type LightMediaMap = Record<Appearance, Record<string, LightMediaEntry>> & {
  /** Versión única: se usa en las dos apariencias cuando no hay versión propia de la actual. */
  plain: Record<string, LightMediaEntry>;
};

/** Las figuras de la app sustituyen a lo que había en Admin; lo que se suba desde esta fecha manda sobre ellas (`LightMedia.replacesFigures` en la app). */
export const REPLACES_FIGURES_SINCE = "2026-12-29T20:00:00Z";

type Row = { created_at?: string; kind: string; url: string; source: string; exercises: { name: string } | null };

export const buildLightMediaMap = (rows: Row[]): LightMediaMap => {
  const map: LightMediaMap = { light: {}, dark: {}, plain: {} };
  for (const row of rows) {
    const name = row.exercises?.name;
    const mode: Appearance | "plain" | null = row.source === LIGHT_MEDIA_SOURCE ? "light"
      : row.source === DARK_MEDIA_SOURCE ? "dark"
      : row.source === PLAIN_MEDIA_SOURCE ? "plain" : null;
    if (!name || !row.url || !mode) continue;
    const entry = (map[mode][name] ??= {});
    if (row.kind === "loop") entry.loop = row.url;
    else if (row.kind === "image") entry.image = row.url;
    if (row.created_at && Date.parse(row.created_at) >= Date.parse(REPLACES_FIGURES_SINCE)) entry.fresh = true;
  }
  return map;
};

/**
 * La imagen a enseñar en este modo: la animación en la ficha y la miniatura en listas (si no hay
 * miniatura, la animación). Manda la versión de la apariencia actual y, si no hay, la única; sin
 * ningún medio, `fallback`.
 */
export const pickExerciseImage = (
  map: LightMediaMap | undefined,
  name: string | null | undefined,
  fallback: string | null | undefined,
  light: boolean,
  hero: boolean,
): string | null | undefined => {
  const entry = name && map ? map[light ? "light" : "dark"][name] ?? map.plain[name] : undefined;
  // La figura propia de Autopilot, salvo que en Admin se haya subido otra después (como `BundledFigure` en la app).
  const own = entry?.fresh ? null : figureImage(name, light, hero);
  if (own) return own;
  if (entry) return (hero ? entry.loop ?? entry.image : entry.image ?? entry.loop) ?? fallback;
  return fallback;
};

export const fetchLightMedia = async (): Promise<LightMediaMap> => {
  const { data, error } = await supabase
    .from("exercise_media")
    .select("kind, url, source, created_at, exercises(name)")
    .in("source", [LIGHT_MEDIA_SOURCE, DARK_MEDIA_SOURCE, PLAIN_MEDIA_SOURCE])
    .eq("status", "approved");
  if (error) throw error;
  return buildLightMediaMap((data ?? []) as unknown as Row[]);
};

// Almacén de módulo (sin proveedor): una consulta por sesión, compartida por todos los componentes.
let cache: LightMediaMap | undefined;
let pending: Promise<void> | null = null;
let syncedAt = 0;
/** Un minuto: navegar por la app no repite la consulta; volver a la pestaña (o a la app) sí la relee. */
const STALE_AFTER = 60_000;
const listeners = new Set<() => void>();
const subscribe = (fn: () => void) => { listeners.add(fn); return () => listeners.delete(fn); };
const ensureLoaded = () => {
  if (cache || pending) return;
  pending = fetchLightMedia()
    .then((map) => { cache = map; syncedAt = Date.now(); listeners.forEach((fn) => fn()); })
    .catch(() => { /* sin sesión o sin red: se reintenta la próxima vez */ })
    .finally(() => { pending = null; });
};
/** Lo que se ha subido en Admin para sustituir a la figura de un ejercicio, o `null`. */
export const replacementFigure = (name: string): string | null => {
  const entry = [cache?.plain[name], cache?.dark[name], cache?.light[name]].find((item) => item?.fresh);
  return entry ? entry.loop ?? entry.image ?? null : null;
};
/** Admin: tras subir o quitar una versión, se vuelve a pedir para verla al momento. */
export const reloadLightMedia = () => { cache = undefined; syncedAt = 0; ensureLoaded(); };
/** Al volver a la pestaña, lo administrado en Admin → Ejercicios aparece sin recargar la página. */
export const refreshLightMediaIfStale = () => { if (Date.now() - syncedAt > STALE_AFTER) reloadLightMedia(); };
if (typeof document !== "undefined") {
  document.addEventListener("visibilitychange", () => {
    if (document.visibilityState === "visible") refreshLightMediaIfStale();
  });
}

/** Sin sesión (landing) la consulta devuelve vacío y se usa la imagen de siempre. */
export const useLightMedia = () => {
  const { resolvedTheme } = useTheme();
  const light = resolvedTheme === "light";
  const map = useSyncExternalStore(subscribe, () => cache, () => undefined);
  useEffect(() => { ensureLoaded(); }, []);
  return { map, light };
};

/** Atajo para componentes: la imagen de `name` según la apariencia actual. */
export const useExerciseImage = (name: string | null | undefined, fallback: string | null | undefined, hero = false) => {
  const { map, light } = useLightMedia();
  return pickExerciseImage(map, name, fallback, light, hero);
};
