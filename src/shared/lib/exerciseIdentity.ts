import { nameKey } from "@/shared/lib/exerciseLibrary";

/**
 * Identidad de un ejercicio: la biblioteca (`exercises`) es la fuente de verdad y todo lo que
 * guarda un nombre (workout_logs, personal_records, el plan…) es una copia que puede envejecer.
 * Aquí se resuelve esa copia contra la ficha actual: primero por `exercise_id` (cuando la fila lo
 * tiene) y, si no, por nombre normalizado o alias (`alt_names`, donde un renombre deja el anterior).
 * La app nativa replica estas reglas en `ProgressCompute` (`ProgressModel.swift`).
 */
export interface ExerciseIdentity {
  id: string;
  name: string;
  altNames: string[];
  image?: string | null;
}

export interface ExerciseIndex {
  byId: Record<string, ExerciseIdentity>;
  byKey: Record<string, ExerciseIdentity>;
}

export const EMPTY_EXERCISE_INDEX: ExerciseIndex = { byId: {}, byKey: {} };

/** Índice por id y por nombre/alias normalizado (misma clave que `public.exercise_name_key`). */
export function buildExerciseIndex(entries: ExerciseIdentity[]): ExerciseIndex {
  const byId: Record<string, ExerciseIdentity> = {};
  const byKey: Record<string, ExerciseIdentity> = {};
  for (const entry of entries) {
    if (!entry.id || !entry.name) continue;
    byId[entry.id] = entry;
  }
  // Dos pasadas: el nombre propio de una ficha siempre manda sobre el alias de otra.
  for (const entry of entries) {
    const key = nameKey(entry.name);
    if (key && entry.id && !byKey[key]) byKey[key] = entry;
  }
  for (const entry of entries) {
    for (const alt of entry.altNames) {
      const key = nameKey(alt);
      if (key && entry.id && !byKey[key]) byKey[key] = entry;
    }
  }
  return { byId, byKey };
}

/** Lo que guarda una fila: su nombre denormalizado y, si existe, el id del ejercicio. */
export interface StoredExerciseRef {
  exercise_id?: string | null;
  exercise_name: string;
}

/** Ficha actual del ejercicio o `null` si no está en la biblioteca (borrado, sin red la primera vez…). */
export function identityOf(index: ExerciseIndex, ref: StoredExerciseRef): ExerciseIdentity | null {
  if (ref.exercise_id && index.byId[ref.exercise_id]) return index.byId[ref.exercise_id];
  const key = nameKey(ref.exercise_name);
  return key ? index.byKey[key] ?? null : null;
}

/** Nombre actual: el de la biblioteca si se reconoce; si no, el guardado (nunca se pierde). */
export function currentExerciseName(index: ExerciseIndex, ref: StoredExerciseRef): string {
  return identityOf(index, ref)?.name ?? ref.exercise_name;
}

/** Clave estable para agrupar: el id de la biblioteca o, sin ficha, el nombre normalizado. */
export function exerciseGroupKey(index: ExerciseIndex, ref: StoredExerciseRef): string {
  const entry = identityOf(index, ref);
  return entry ? `id:${entry.id}` : `name:${nameKey(ref.exercise_name)}`;
}

/**
 * Alias que se guardan al renombrar: el nombre anterior queda en `alt_names` y las filas viejas
 * (sin `exercise_id`) siguen resolviendo a la ficha actual. Sin duplicados ni el nombre propio.
 */
export function withExerciseAlias(altNames: string[], previousName: string, currentName: string): string[] {
  const own = nameKey(currentName);
  const seen = new Set<string>();
  const aliases: string[] = [];
  for (const label of [...altNames, previousName]) {
    const key = nameKey(label);
    if (!key || key === own || seen.has(key)) continue;
    seen.add(key);
    aliases.push(label);
  }
  return aliases;
}
