import { useEffect, useMemo, useSyncExternalStore } from "react";
import { supabase } from "@/shared/integrations/supabase/client";
import { MUSCLE_GROUPS } from "@/shared/types/training";

/**
 * Grupos musculares de la biblioteca, editables desde Admin → Ejercicios (12-2026).
 * Hasta ahora eran la constante `MUSCLE_GROUPS`; ahora viven en `muscle_groups` y el
 * admin puede añadir, renombrar, reordenar y eliminar. Si la migración aún no está
 * aplicada (o no hay red) se usa la misma lista de siempre como respaldo.
 *
 * El grupo del ejercicio sigue siendo `exercises.muscle_group` (texto): al renombrar o
 * eliminar un grupo se actualizan también los ejercicios que lo usaban, para que la
 * biblioteca no se quede con grupos huérfanos.
 */

export type MuscleGroup = { id: string; slug: string; name: string; sort: number };

/** Misma lista que antes + «Abdominales» (y «Otro», que el formulario ya ofrecía). */
export const FALLBACK_MUSCLE_GROUPS: readonly string[] = Array.from(
  new Set<string>([...MUSCLE_GROUPS, "Abdominales", "Otro"]),
);

/** «Bíceps» → «biceps», «Cuerpo completo» → «cuerpo-completo». */
export const muscleGroupSlug = (name: string): string =>
  name
    .trim()
    .toLowerCase()
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-|-$/g, "") || "grupo";

const FALLBACK_ROWS: MuscleGroup[] = FALLBACK_MUSCLE_GROUPS.map((name, index) => ({
  id: `fallback-${muscleGroupSlug(name)}`,
  slug: muscleGroupSlug(name),
  name,
  sort: (index + 1) * 10,
}));

export const fetchMuscleGroups = async (): Promise<MuscleGroup[]> => {
  const { data, error } = await supabase
    .from("muscle_groups")
    .select("id, slug, name, sort")
    .order("sort")
    .order("name");
  if (error) throw error;
  return (data ?? []) as MuscleGroup[];
};

// Almacén de módulo: una consulta por sesión, compartida por el formulario, el filtro y el editor.
let cache: MuscleGroup[] | undefined;
let pending: Promise<void> | null = null;
const listeners = new Set<() => void>();
const subscribe = (fn: () => void) => { listeners.add(fn); return () => listeners.delete(fn); };
const notify = () => listeners.forEach((fn) => fn());

const ensureLoaded = () => {
  if (cache || pending) return;
  pending = fetchMuscleGroups()
    .then((rows) => { cache = rows; notify(); })
    .catch(() => { /* migración pendiente o sin red: se queda la lista de respaldo */ })
    .finally(() => { pending = null; });
};

/** Tras crear, renombrar, reordenar o eliminar, se vuelve a pedir para verlo al momento. */
export const reloadMuscleGroups = async () => {
  cache = await fetchMuscleGroups();
  notify();
};

export const useMuscleGroups = () => {
  const groups = useSyncExternalStore(subscribe, () => cache ?? FALLBACK_ROWS, () => FALLBACK_ROWS);
  const names = useMemo(() => groups.map((group) => group.name), [groups]);
  useEffect(() => { ensureLoaded(); }, []);
  return { groups, names };
};

const duplicateName = (name: string) =>
  new Error(`Ya hay un grupo llamado «${name}».`);

export const createMuscleGroup = async (name: string): Promise<MuscleGroup> => {
  const clean = name.trim();
  if (!clean) throw new Error("Escribe un nombre para el grupo.");
  const rows = cache ?? FALLBACK_ROWS;
  if (rows.some((group) => group.name.toLowerCase() === clean.toLowerCase())) throw duplicateName(clean);
  const sort = rows.reduce((max, group) => Math.max(max, group.sort), 0) + 10;
  const { data, error } = await supabase
    .from("muscle_groups")
    .insert({ slug: muscleGroupSlug(clean), name: clean, sort })
    .select("id, slug, name, sort")
    .single();
  if (error) {
    if (/duplicate|unique/i.test(error.message)) throw duplicateName(clean);
    throw error;
  }
  await reloadMuscleGroups();
  return data as MuscleGroup;
};

export const renameMuscleGroup = async (id: string, oldName: string, name: string): Promise<void> => {
  const clean = name.trim();
  if (!clean) throw new Error("Escribe un nombre para el grupo.");
  if (clean === oldName) return;
  const rows = cache ?? FALLBACK_ROWS;
  if (rows.some((group) => group.id !== id && group.name.toLowerCase() === clean.toLowerCase())) throw duplicateName(clean);
  const { error } = await supabase
    .from("muscle_groups")
    .update({ name: clean, slug: muscleGroupSlug(clean) })
    .eq("id", id);
  if (error) {
    if (/duplicate|unique/i.test(error.message)) throw duplicateName(clean);
    throw error;
  }
  // Los ejercicios que ya usaban el nombre anterior pasan al nuevo (la biblioteca no se rompe).
  const { error: exError } = await supabase.from("exercises").update({ muscle_group: clean }).eq("muscle_group", oldName);
  if (exError) throw exError;
  await reloadMuscleGroups();
};

/** Elimina el grupo y deja sin grupo a sus ejercicios (no se borra ningún ejercicio). */
export const deleteMuscleGroup = async (id: string, name: string): Promise<void> => {
  const { error } = await supabase.from("muscle_groups").delete().eq("id", id);
  if (error) throw error;
  const { error: exError } = await supabase.from("exercises").update({ muscle_group: null }).eq("muscle_group", name);
  if (exError) throw exError;
  await reloadMuscleGroups();
};

/** Sube o baja el grupo una posición (delta -1 / +1) e intercambia su orden con el vecino. */
export const moveMuscleGroup = async (id: string, delta: -1 | 1): Promise<void> => {
  const rows = cache ?? FALLBACK_ROWS;
  const index = rows.findIndex((group) => group.id === id);
  const target = index + delta;
  if (index === -1 || target < 0 || target >= rows.length) return;
  // `sort` puede venir repetido de la semilla: se reasigna por posición para que el cambio sea estable.
  const ordered = rows.map((group) => group.id);
  [ordered[index], ordered[target]] = [ordered[target], ordered[index]];
  const updates = ordered.map((groupId, position) => ({ id: groupId, sort: (position + 1) * 10 }));
  const results = await Promise.all(
    updates.map((update) => supabase.from("muscle_groups").update({ sort: update.sort }).eq("id", update.id)),
  );
  const failed = results.find((result) => result.error);
  if (failed?.error) throw failed.error;
  await reloadMuscleGroups();
};
