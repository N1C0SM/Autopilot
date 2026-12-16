import { useEffect, useState } from "react";
import { supabase } from "@/shared/integrations/supabase/client";
import { fetchAllRows } from "@/shared/lib/fetchAllRows";
import { buildExerciseIndex, EMPTY_EXERCISE_INDEX, type ExerciseIdentity, type ExerciseIndex } from "@/shared/lib/exerciseIdentity";

/**
 * Índice ligero de la biblioteca (id, nombre, alias y foto) para poner al día los nombres que
 * guardan los registros (Progreso → Fuerza y Récords). Se pinta lo último conocido al instante y
 * se relee al abrir la pantalla, como `ExerciseLibraryView` en la app: lo que se renombre en
 * Admin → Ejercicios aparece sin reinstalar ni recargar.
 */
const STORE = "ap:exercise-identity-v1";
const SELECT = "id, name, alt_names, image_url";

type Row = { id: string; name: string; alt_names: string[] | null; image_url: string | null };

const readStore = (): ExerciseIdentity[] => {
  if (typeof localStorage === "undefined") return [];
  try {
    const value: unknown = JSON.parse(localStorage.getItem(STORE) ?? "[]");
    return Array.isArray(value) ? value as ExerciseIdentity[] : [];
  } catch {
    return [];
  }
};

let cache: ExerciseIndex | null = null;
let inflight: Promise<ExerciseIndex> | null = null;

/** Una sola descarga a la vez; el índice bueno queda en memoria (y en disco) para la próxima apertura. */
const refreshIdentity = (): Promise<ExerciseIndex> => (inflight ??= (async () => {
  const { data, error } = await fetchAllRows<Row>((from, to) => supabase
    .from("exercises")
    .select(SELECT)
    .order("name")
    .order("id")
    .range(from, to));
  if (error) throw error;
  const entries: ExerciseIdentity[] = data.map((row) => ({
    id: row.id,
    name: row.name,
    altNames: row.alt_names ?? [],
    image: row.image_url,
  }));
  try { localStorage.setItem(STORE, JSON.stringify(entries)); } catch { /* sin almacenamiento */ }
  cache = buildExerciseIndex(entries);
  return cache;
})().finally(() => { inflight = null; }));

/** Admin: tras renombrar, la próxima lectura del índice vuelve a pedirse. */
export const reloadExerciseIdentity = () => { cache = null; };

export function useExerciseIdentity(): ExerciseIndex {
  const [index, setIndex] = useState<ExerciseIndex>(() => cache ?? buildExerciseIndex(readStore()));

  useEffect(() => {
    let alive = true;
    if (cache) setIndex(cache);
    refreshIdentity()
      .then((next) => { if (alive) setIndex(next); })
      .catch(() => { /* sin red: se queda lo último conocido */ });
    return () => { alive = false; };
  }, []);

  return index ?? EMPTY_EXERCISE_INDEX;
}
