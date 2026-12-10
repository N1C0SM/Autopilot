import { useEffect, useSyncExternalStore } from "react";
import { useTheme } from "next-themes";
import { supabase } from "@/shared/integrations/supabase/client";

/**
 * Miniatura y animación de cada ejercicio POR APARIENCIA (12-2026), como `LightMedia.swift`.
 * Viven en `exercise_media`: `source` = 'modo-claro' o 'modo-oscuro'; `kind = 'image'` es la miniatura
 * fija (listas) y `kind = 'loop'` la animación GIF/APNG (ficha y entreno). Sin versión para el modo
 * actual se usa la imagen de siempre (`exercises.image_url`).
 */
export const LIGHT_MEDIA_SOURCE = "modo-claro";
export const DARK_MEDIA_SOURCE = "modo-oscuro";
export type Appearance = "light" | "dark";
export const MEDIA_SOURCE: Record<Appearance, string> = { light: LIGHT_MEDIA_SOURCE, dark: DARK_MEDIA_SOURCE };

export type LightMediaEntry = { image?: string; loop?: string };
export type LightMediaMap = Record<Appearance, Record<string, LightMediaEntry>>;

type Row = { kind: string; url: string; source: string; exercises: { name: string } | null };

export const buildLightMediaMap = (rows: Row[]): LightMediaMap => {
  const map: LightMediaMap = { light: {}, dark: {} };
  for (const row of rows) {
    const name = row.exercises?.name;
    const mode: Appearance | null = row.source === LIGHT_MEDIA_SOURCE ? "light" : row.source === DARK_MEDIA_SOURCE ? "dark" : null;
    if (!name || !row.url || !mode) continue;
    const entry = (map[mode][name] ??= {});
    if (row.kind === "loop") entry.loop = row.url;
    else if (row.kind === "image") entry.image = row.url;
  }
  return map;
};

/** La imagen a enseñar en este modo: la animación en la ficha, la miniatura en listas; si no hay, `fallback`. */
export const pickExerciseImage = (
  map: LightMediaMap | undefined,
  name: string | null | undefined,
  fallback: string | null | undefined,
  light: boolean,
  hero: boolean,
): string | null | undefined => {
  if (!name || !map) return fallback;
  const entry = map[light ? "light" : "dark"][name];
  if (!entry) return fallback;
  return (hero ? entry.loop ?? entry.image : entry.image ?? entry.loop) ?? fallback;
};

export const fetchLightMedia = async (): Promise<LightMediaMap> => {
  const { data, error } = await supabase
    .from("exercise_media")
    .select("kind, url, source, exercises(name)")
    .in("source", [LIGHT_MEDIA_SOURCE, DARK_MEDIA_SOURCE])
    .eq("status", "approved");
  if (error) throw error;
  return buildLightMediaMap((data ?? []) as unknown as Row[]);
};

// Almacén de módulo (sin proveedor): una consulta por sesión, compartida por todos los componentes.
let cache: LightMediaMap | undefined;
let pending: Promise<void> | null = null;
const listeners = new Set<() => void>();
const subscribe = (fn: () => void) => { listeners.add(fn); return () => listeners.delete(fn); };
const ensureLoaded = () => {
  if (cache || pending) return;
  pending = fetchLightMedia()
    .then((map) => { cache = map; listeners.forEach((fn) => fn()); })
    .catch(() => { /* sin sesión o sin red: se reintenta la próxima vez */ })
    .finally(() => { pending = null; });
};
/** Admin: tras subir o quitar una versión, se vuelve a pedir para verla al momento. */
export const reloadLightMedia = () => { cache = undefined; ensureLoaded(); };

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
