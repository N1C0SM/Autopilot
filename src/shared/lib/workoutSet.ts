export interface WorkoutSetInput {
  reps: number;
  weight: string;
}

/** Una bajada del dropset: se hace justo después del segmento anterior, sin descansar. */
export interface WorkoutSetDrop {
  reps: number;
  weight: string;
}

export interface WorkoutSetLog extends WorkoutSetInput {
  done: boolean;
  /**
   * Bajadas del dropset. Es opcional a propósito: las series que ya están
   * guardadas en `workout_logs.sets_completed` no tienen este campo y se leen
   * como series sin bajadas, sin migración ni errores.
   */
  drops?: WorkoutSetDrop[];
  /**
   * Serie de calentamiento. También es opcional a propósito: las series ya
   * guardadas no tienen este campo y se leen como series normales de trabajo,
   * sin migración. Solo se escribe cuando la serie es de calentamiento.
   */
  isWarmup?: boolean;
  /** Serie llevada al fallo (como en la app). Opcional: las series guardadas sin él son normales. */
  failure?: boolean;
}

export function getWorkoutSetDrops(set: { drops?: WorkoutSetDrop[] }): WorkoutSetDrop[] {
  return Array.isArray(set.drops) ? set.drops : [];
}

/**
 * Volumen de una serie: el segmento principal y todas sus bajadas, porque cada bajada del
 * dropset es otro esfuerzo al fallo con su peso y sus reps. Sin peso válido, ese segmento suma 0.
 */
export function workoutSetVolume(set: WorkoutSetInput & { drops?: WorkoutSetDrop[] }): number {
  const kg = (text: string) => {
    const value = Number(text.trim().replace(",", "."));
    return Number.isFinite(value) && value > 0 ? value : 0;
  };
  return [set, ...getWorkoutSetDrops(set)].reduce((total, segment) => total + kg(segment.weight) * Math.max(0, segment.reps), 0);
}

/**
 * Una serie es de calentamiento solo si el campo vale exactamente `true`. Cualquier
 * otro valor (incluido el campo ausente de los registros antiguos) es serie de trabajo.
 */
export function isWorkoutSetWarmup(set: { isWarmup?: unknown }): boolean {
  return set.isWarmup === true;
}

/** Marca o desmarca la serie como calentamiento. Al desmarcarla el campo desaparece del JSON guardado. */
export function setWorkoutSetWarmup(set: WorkoutSetLog, warmup: boolean): WorkoutSetLog {
  const next: WorkoutSetLog = { ...set };
  if (warmup) next.isWarmup = true;
  else delete next.isWarmup;
  return next;
}

/** Las repeticiones del plan vienen como texto («6-12», «10», «20-40s»): la serie empieza por la primera cifra (`GymExercise.firstReps` en la app). */
export const firstReps = (reps: unknown): number => Number(String(reps ?? "").match(/\d+/)?.[0] ?? 0) || 10;

export function createWorkoutSetLogs(
  exercises: Array<{
    name: string;
    series: number;
    reps: number | string;
    weight?: string | null;
    set_kinds?: Array<"warmup" | "normal" | "failure" | "drop"> | null;
    /** Bajadas del dropset por serie, tal como se programaron en el plan. */
    set_drops?: (WorkoutSetDrop[] | null)[] | null;
    /** Kilos y repeticiones de cada serie, si en la rutina no son iguales. */
    set_targets?: { weight: string; reps: string }[] | null;
  }>,
  previousLogs: Record<string, WorkoutSetLog[]> = {},
): Record<string, WorkoutSetLog[]> {
  return Object.fromEntries(exercises.map((exercise) => [
    exercise.name,
    Array.from({ length: exercise.series }, (_, index) => {
      const previous = previousLogs[exercise.name]?.[index];
      const canReuse = previous?.done && Number.isInteger(previous.reps) && previous.reps > 0;
      const target = exercise.set_targets?.[index];
      const planWeight = target?.weight ?? exercise.weight;
      const planReps = firstReps(target?.reps ?? exercise.reps);
      const drops = canReuse ? getWorkoutSetDrops(previous) : [];
      const log: WorkoutSetLog = {
        reps: canReuse ? previous.reps : planReps,
        weight: canReuse && typeof previous.weight === "string" ? previous.weight : planWeight === "0" ? "" : planWeight || "",
        done: false,
        // La marca de calentamiento se copia de la sesión anterior; el resto de
        // series conserva exactamente el mismo formato de siempre.
        ...(canReuse && isWorkoutSetWarmup(previous) ? { isWarmup: true } : {}),
        // Solo las series que de verdad tenían bajadas llevan el campo: el resto
        // conserva exactamente el mismo formato de siempre.
        ...(drops.length > 0 ? { drops: drops.map((drop) => ({ ...drop })) } : {}),
      };
      // La rutina manda: el tipo que eligió en el editor se aplica encima de lo copiado.
      const planned = exercise.set_kinds?.[index];
      if (planned === "warmup") { log.isWarmup = true; delete log.failure; delete log.drops; }
      else if (planned === "failure") { log.failure = true; delete log.isWarmup; delete log.drops; }
      else if (planned === "drop") {
        delete log.isWarmup; delete log.failure;
        const plannedDrops = exercise.set_drops?.[index];
        if (plannedDrops?.length) {
          const previousDrops = previous?.drops;
          log.drops = plannedDrops.map((plannedDrop, di) => ({
            weight: suggestDropWeight(plannedDrop, previousDrops, di),
            reps: previousDrops?.[di]?.reps ?? plannedDrop.reps,
          }));
        } else if (!log.drops?.length) { log.drops = [{ weight: "", reps: log.reps }]; }
      }
      else if (planned === "normal") { delete log.isWarmup; delete log.failure; delete log.drops; }
      return log;
    }),
  ]));
}

export function addWorkoutSetDrop(set: WorkoutSetLog): WorkoutSetLog {
  const drops = getWorkoutSetDrops(set);
  const reference = drops[drops.length - 1] ?? set;
  return { ...set, drops: [...drops, { weight: "", reps: reference.reps }] };
}

export function updateWorkoutSetDrop(
  set: WorkoutSetLog,
  dropIndex: number,
  patch: Partial<WorkoutSetDrop>,
): WorkoutSetLog {
  const drops = getWorkoutSetDrops(set);
  if (dropIndex < 0 || dropIndex >= drops.length) return set;
  return {
    ...set,
    drops: drops.map((drop, index) => (index === dropIndex ? { ...drop, ...patch } : drop)),
  };
}

/** Quita una bajada. Al quedarse sin bajadas el campo desaparece del JSON guardado. */
export function removeWorkoutSetDrop(set: WorkoutSetLog, dropIndex: number): WorkoutSetLog {
  const drops = getWorkoutSetDrops(set).filter((_, index) => index !== dropIndex);
  const next: WorkoutSetLog = { ...set };
  if (drops.length > 0) next.drops = drops;
  else delete next.drops;
  return next;
}

/** Resumen legible de la serie entera: "80 × 8 + 60 × 8 + 40 × 10". */
export function formatWorkoutSetSummary(set: WorkoutSetInput & { drops?: WorkoutSetDrop[] }): string {
  const segments: WorkoutSetInput[] = [set, ...getWorkoutSetDrops(set)];
  return segments.map((segment) => `${segment.weight.trim() || "—"} × ${segment.reps}`).join(" + ");
}

export function getWorkoutSetInputError(set: WorkoutSetInput): string | null {
  if (!Number.isInteger(set.reps) || set.reps <= 0) {
    return "Introduce al menos una repetición válida antes de marcar la serie.";
  }

  const weight = set.weight.trim().replace(",", ".");
  if (weight !== "" && (!Number.isFinite(Number(weight)) || Number(weight) < 0)) {
    return "Revisa la carga: usa un número válido o déjala vacía para peso corporal.";
  }

  return null;
}

export function getWorkoutSetDropInputError(drop: WorkoutSetDrop): string | null {
  if (!Number.isInteger(drop.reps) || drop.reps <= 0) {
    return "Cada bajada necesita al menos una repetición válida antes de marcar la serie.";
  }

  const weight = drop.weight.trim().replace(",", ".");
  if (weight !== "" && (!Number.isFinite(Number(weight)) || Number(weight) < 0)) {
    return "Revisa la carga de las bajadas: usa un número válido o déjala vacía.";
  }

  return null;
}

export function getWorkoutSetDropsInputError(set: { drops?: WorkoutSetDrop[] }): string | null {
  for (const drop of getWorkoutSetDrops(set)) {
    const error = getWorkoutSetDropInputError(drop);
    if (error) return error;
  }

  return null;
}

/** Sugiere el peso de una bajada del dropset: mantiene el peso de la sesión anterior si lo tenía,
 * o usa el peso programado en el plan (normalmente vacío). */
export function suggestDropWeight(
  plannedDrop: WorkoutSetDrop,
  previousDrops: WorkoutSetDrop[] | undefined,
  dropIndex: number,
): string {
  const prev = previousDrops?.[dropIndex];
  if (prev?.weight.trim()) return prev.weight;
  return plannedDrop.weight;
}

/** Peso con el que se confirma una serie: lo escrito manda; si está vacío se usa la sugerencia visible solo si es un peso válido. */
export function resolveConfirmWeight(typed: string, suggested?: string | null): string {
  if (typed.trim()) return typed;
  const s = (suggested ?? "").trim().replace(",", ".");
  return s && Number.isFinite(Number(s)) && Number(s) > 0 ? (suggested ?? "").trim() : typed;
}

/** Tipo de serie, como en Hevy: calentamiento, normal, al fallo o dropset (igual que `SetKind` en la app). */
export type WorkoutSetKind = "warmup" | "normal" | "failure" | "drop";

export const SET_KINDS: Array<{ kind: WorkoutSetKind; letter: string; title: string; detail: string }> = [
  { kind: "warmup", letter: "C", title: "Calentamiento", detail: "Para entrar en calor. No cuenta en tus cifras." },
  { kind: "normal", letter: "1", title: "Normal", detail: "Una serie de trabajo." },
  { kind: "failure", letter: "F", title: "Al fallo", detail: "Hasta que no sale ni una repetición más." },
  { kind: "drop", letter: "D", title: "Drop set", detail: "Bajas el peso y sigues, sin descanso." },
];

export function getWorkoutSetKind(set: WorkoutSetLog): WorkoutSetKind {
  if (isWorkoutSetWarmup(set)) return "warmup";
  // Un dropset es por definición todas sus bajadas al fallo: manda sobre la marca de fallo.
  if (getWorkoutSetDrops(set).length > 0) return "drop";
  if (set.failure === true) return "failure";
  return "normal";
}

/** Un toque y la serie cambia de tipo. Drop set añade su primera bajada si aún no tiene. */
export function setWorkoutSetKind(set: WorkoutSetLog, kind: WorkoutSetKind): WorkoutSetLog {
  const next: WorkoutSetLog = { ...set };
  delete next.isWarmup;
  delete next.failure;
  if (kind !== "drop") delete next.drops;
  if (kind === "warmup") next.isWarmup = true;
  if (kind === "failure") next.failure = true;
  return kind === "drop" && getWorkoutSetDrops(next).length === 0 ? addWorkoutSetDrop(next) : next;
}
