import { markEditedDays } from "@/shared/lib/customRoutines";
import { DAYS, type DayPlan, type GymExerciseEntry, type WorkoutSetDrop } from "@/shared/types/training";

/**
 * Valores del editor de rutina (`PlanEditor` + `ExerciseRowEditor` en la web, `PlanEditorView` +
 * `PlanExerciseRow` en la app; el espejo nativo es `PlanEditorValues`, con las mismas reglas y los
 * mismos patrones). Lo guardado se respeta tal cual: unas reps «8-12», «20-60s» o un descanso
 * «75 s» / «2 min» no se convierten al abrir ni al guardar; solo cambian cuando el usuario pulsa
 * − / +, escribe en el campo, cambia entre «Fijo» y «Rango» o elige otro descanso.
 *
 * Al cambiar algo se escribe en el formato del generador de planes: reps «10», «8-12», «30s» o
 * «20-60s» (isométricos en segundos) y descansos «90s», «180s».
 */

// ─── Repeticiones ────────────────────────────────────────────────────────────

/** «» son repeticiones; «s», segundos (isométricos: «20-60s»). */
export type RepsUnit = "" | "s";

/** Reps leídas: un número, un rango o un texto que no se entiende («AMRAP»), que se enseña tal cual. */
export type RepsValue =
  | { kind: "fixed"; value: number; unit: RepsUnit }
  | { kind: "range"; min: number; max: number; unit: RepsUnit }
  | { kind: "text"; text: string; value: number };

/** «10», «8-12», «8 – 12», «30s», «20-60 s». Mismo patrón que `PlanEditorValues.repsPattern`. */
export const REPS_PATTERN = /^(\d{1,3})(?:\s*-\s*(\d{1,3}))?(\s*s)?$/i;

/** Márgenes de − / +: reps de 1 en 1 (1–100) y segundos de 5 en 5 (5–600). `spread` abre un rango desde un número. */
export const repsLimits = (unit: RepsUnit) =>
  unit === "s" ? { min: 5, max: 600, step: 5, spread: 10 } : { min: 1, max: 100, step: 1, spread: 2 };

const clamp = (n: number, lo: number, hi: number) => Math.max(lo, Math.min(hi, n));
const firstNumber = (text: string): number | null => {
  const m = text.match(/\d+/);
  return m ? Number(m[0]) : null;
};

/** Reps tal como están guardadas («10», «8-12», «30 s»); sin dato, «10». */
export const repsText = (reps: unknown): string => String(reps ?? "").trim() || "10";

export const parseReps = (reps: unknown): RepsValue => {
  const text = repsText(reps);
  const m = text.replace(/[–—]/g, "-").match(REPS_PATTERN);
  if (!m) return { kind: "text", text, value: firstNumber(text) ?? 10 };
  const a = Number(m[1]);
  const unit: RepsUnit = m[3] ? "s" : "";
  if (m[2] === undefined || Number(m[2]) === a) return { kind: "fixed", value: a, unit };
  const b = Number(m[2]);
  return { kind: "range", min: Math.min(a, b), max: Math.max(a, b), unit };
};

/** Unidad de unas reps leídas (un texto suelto cuenta como repeticiones). */
export const repsUnit = (v: RepsValue): RepsUnit => (v.kind === "text" ? "" : v.unit);

/** Lo que se guarda: «10», «8-12», «30s», «20-60s» (un texto sin tocar, tal cual). */
export const formatReps = (v: RepsValue): string =>
  v.kind === "text" ? v.text : `${v.kind === "fixed" ? v.value : `${v.min}-${v.max}`}${v.unit}`;

/** «Rango» desde un número: se abre a su alrededor («10» → «8-12», «30s» → «20-40s»). */
export const toRange = (v: RepsValue): RepsValue => {
  if (v.kind === "range") return v;
  const unit = repsUnit(v);
  const { min, max, step, spread } = repsLimits(unit);
  const lo = clamp(v.value - spread, min, max - step);
  const hi = clamp(v.value + spread, lo + step, max);
  return { kind: "range", min: lo, max: hi, unit };
};

/** «Fijo» desde un rango: su número central («8-12» → «10», «20-60s» → «40s»). */
export const toFixed = (v: RepsValue): RepsValue => {
  if (v.kind === "fixed") return v;
  if (v.kind === "text") return { kind: "fixed", value: clamp(v.value, 1, 100), unit: "" };
  return { kind: "fixed", value: Math.floor((v.min + v.max + 1) / 2), unit: v.unit };
};

/** Reps en el resumen de la fila: «10 reps», «1 rep», «8-12 reps», «30 s», «20-60 s» o el texto guardado. */
export const repsLabel = (reps: unknown): string => {
  const v = parseReps(reps);
  if (v.kind === "text") return /\p{L}/u.test(v.text) ? v.text : `${v.text} reps`;
  const figure = v.kind === "fixed" ? `${v.value}` : `${v.min}-${v.max}`;
  if (v.unit === "s") return `${figure} s`;
  return `${figure} ${v.kind === "fixed" && v.value === 1 ? "rep" : "reps"}`;
};

/** Lo mismo para VoiceOver: «de 8 a 12 repeticiones», «30 segundos». */
export const repsSpoken = (reps: unknown): string => {
  const v = parseReps(reps);
  if (v.kind === "text") return v.text;
  const noun = v.unit === "s" ? ["segundo", "segundos"] : ["repetición", "repeticiones"];
  if (v.kind === "range") return `de ${v.min} a ${v.max} ${noun[1]}`;
  return `${v.value} ${v.value === 1 ? noun[0] : noun[1]}`;
};

/** Reps nuevas del ejercicio. Una cifra suelta sigue siendo número si el plan ya la tenía como número. */
export const withReps = (ex: GymExerciseEntry, reps: string): GymExerciseEntry => {
  const keepNumber = /^\d+$/.test(reps) && typeof ex.reps !== "string";
  return { ...ex, reps: (keepNumber ? Number(reps) : reps) as GymExerciseEntry["reps"] };
};

// ─── Descanso ────────────────────────────────────────────────────────────────

/** «Otro» descanso: de 10 s a 10 min, de 15 en 15 con − / +. */
export const REST_LIMITS = { min: 10, max: 600, step: 15 } as const;

/** «1:30». Mismo patrón que `PlanEditorValues.restClock`. */
export const REST_CLOCK = /^(\d{1,2}):([0-5]\d)$/;
/** «2 min», «2,5 min», «1 min 30 s». Mismo patrón que `PlanEditorValues.restMinutes`. */
export const REST_MINUTES = /^(\d{1,2}(?:[.,]\d)?)\s*min(?:utos?|s)?\.?(?:\s*(\d{1,2})\s*s)?$/i;
/** «90», «90s», «90 s», «90 seg». Mismo patrón que `PlanEditorValues.restPlain`. */
export const REST_PLAIN = /^(\d{1,3})\s*(?:s|seg|segundos?)?\.?$/i;

/** Segundos de un descanso escrito de cualquier forma («90s», «75 s», «2 min», «1:30»); `null` si no se entiende. */
export const restSeconds = (rest: unknown): number | null => {
  const text = String(rest ?? "").trim();
  let m = text.match(REST_CLOCK);
  if (m) return Number(m[1]) * 60 + Number(m[2]);
  m = text.match(REST_MINUTES);
  if (m) return Math.round(Number(m[1].replace(",", ".")) * 60) + (m[2] ? Number(m[2]) : 0);
  m = text.match(REST_PLAIN);
  return m ? Number(m[1]) : null;
};

/** Lo que se guarda al elegir un descanso: el formato del generador («90s», «180s»). */
export const restValue = (seconds: number): string => `${seconds}s`;

/** Descanso en pantalla: «45 s», «90 s», «2 min», «2,5 min», «3 min». */
export const formatRest = (seconds: number): string =>
  seconds < 120 || seconds % 30 !== 0 ? `${seconds} s` : `${Math.floor(seconds / 60)}${seconds % 60 ? ",5" : ""} min`;

/** Lo mismo para VoiceOver: «90 segundos», «2 minutos», «2,5 minutos». */
export const formatRestSpoken = (seconds: number): string =>
  seconds < 120 || seconds % 30 !== 0
    ? `${seconds} ${seconds === 1 ? "segundo" : "segundos"}`
    : `${Math.floor(seconds / 60)}${seconds % 60 ? ",5" : ""} minutos`;

/** Segundos que se enseñan: los guardados, o 90 si no hay descanso (lo mismo que dice el resumen). */
const shownRest = (rest: unknown): number | null =>
  String(rest ?? "").trim() ? restSeconds(rest) : 90;

/** Descanso en el resumen de la fila («180s» → «3 min»); lo que no se entiende, tal cual. */
export const restLabel = (rest: unknown): string => {
  const s = shownRest(rest);
  return s === null ? String(rest).trim() : formatRest(s);
};

export const restSpoken = (rest: unknown): string => {
  const s = shownRest(rest);
  return s === null ? String(rest).trim() : formatRestSpoken(s);
};

/** ¿El descanso es uno de los rápidos? Si no («75 s», «45s»), se ve elegido «Otro», sin cambiarlo. */
export const restIsQuick = (rest: unknown, quick: readonly number[]): boolean => {
  const s = shownRest(rest);
  return s !== null && quick.includes(s);
};

/** Número del que parte el contador de «Otro»: los segundos guardados, su primera cifra o 90. */
export const restBase = (rest: unknown): number =>
  shownRest(rest) ?? firstNumber(String(rest ?? "")) ?? 90;

// ─── Peso ────────────────────────────────────────────────────────────────────

/** Peso en pantalla con coma decimal («62.5» → «62,5»); también si el plan lo guardó como número. */
export const weightText = (weight: unknown): string => String(weight ?? "").replace(".", ",");

/**
 * Peso escrito («62,5»): solo cifras y una coma decimal, guardado con punto («62.5»). Una segunda
 * coma no cuenta («62,5,» sigue siendo «62.5»). Es `PlanEditorValues.typedWeight` en la app.
 */
export const typedWeight = (text: string): string => {
  const [whole, ...decimals] = text.replace(/[^\d.,]/g, "").replace(/,/g, ".").split(".");
  return decimals.length ? `${whole}.${decimals.join("")}` : whole;
};

// ─── Fila y plan ─────────────────────────────────────────────────────────────

export const seriesLabel = (series: unknown): string => {
  const n = Number(series) || 0;
  return `${n} ${n === 1 ? "serie" : "series"}`;
};

/** «3 series · 8-12 reps · 90 s» (y «1 serie», «20-60 s», «3 min»). Es `PlanEditorValues.summary` en la app. */
export const exerciseSummary = (ex: Pick<GymExerciseEntry, "series" | "reps" | "rest">): string =>
  [seriesLabel(ex.series), repsLabel(ex.reps), restLabel(ex.rest)].join(" · ");

/** «Remo con barra: 4 series, de 8 a 12 repeticiones, descanso de 75 segundos». Es `PlanEditorValues.spoken`. */
export const exerciseSpoken = (ex: Pick<GymExerciseEntry, "name" | "series" | "reps" | "rest">): string =>
  `${ex.name}: ${seriesLabel(ex.series)}, ${repsSpoken(ex.reps)}, descanso de ${restSpoken(ex.rest)}`;

/** Clave estable de cada fila (no su posición): al subirla o bajarla sigue abierta. */
export const rowKeys = (list: readonly Pick<GymExerciseEntry, "exercise_id" | "name">[]): string[] => {
  const seen = new Map<string, number>();
  return list.map((ex) => {
    const base = `${ex.exercise_id}|${ex.name}`;
    const n = seen.get(base) ?? 0;
    seen.set(base, n + 1);
    return `${base}#${n}`;
  });
};

const dayIdx = (d: string) => DAYS.indexOf(d as (typeof DAYS)[number]);

/** Orden lunes→domingo y fuera los días de gimnasio vacíos (son descanso). */
export const normalizePlan = (plans: DayPlan[]): DayPlan[] =>
  plans
    .filter((p) => p.type === "actividad" || (p.exercises?.length ?? 0) > 0)
    .sort((a, b) => dayIdx(a.day) - dayIdx(b.day));

/**
 * Lo que se guarda en `training_plan.workouts_json`: el borrador ordenado, sin tocar sus valores, y
 * marcado como tuyo SOLO en los días nuevos o cambiados respecto a `original` (`markEditedDays`).
 * Antes se marcaban todos y el piloto automático dejaba de adaptar sesiones que nadie había tocado.
 */
export const planToSave = (draft: DayPlan[], original: readonly DayPlan[] = []): DayPlan[] =>
  markEditedDays(normalizePlan([...original]), normalizePlan(draft));

/** Tipo de una serie de la rutina, como en el entreno (`WorkoutSetKind`): normal si no hay plan. */
export type RoutineSetKind = "warmup" | "normal" | "failure" | "drop";

/** El ciclo al tocar la serie en el editor: normal → al fallo → dropset → calentamiento → normal. */
const ROUTINE_SET_CYCLE: RoutineSetKind[] = ["normal", "failure", "drop", "warmup"];

export const nextRoutineSetKind = (kind: RoutineSetKind): RoutineSetKind =>
  ROUTINE_SET_CYCLE[(ROUTINE_SET_CYCLE.indexOf(kind) + 1) % ROUTINE_SET_CYCLE.length];

/** Tipo planeado de la serie `index` (normal si la rutina no dice nada o no llega hasta ahí). */
export const routineSetKind = (ex: Pick<GymExerciseEntry, "set_kinds">, index: number): RoutineSetKind =>
  ex.set_kinds?.[index] ?? "normal";

/** Cambia el tipo de una serie; la lista se ajusta a las series del ejercicio (sin huecos).
 * Al pasar a dropset añade una bajada vacía si la serie no tiene; al salir de dropset las quita. */
export const withRoutineSetKind = (ex: GymExerciseEntry, index: number, kind: RoutineSetKind): GymExerciseEntry => {
  const series = Math.max(1, Number(ex.series) || 1);
  const kinds = Array.from({ length: series }, (_, i) => routineSetKind(ex, i));
  const previous = kinds[index];
  kinds[index] = kind;

  let set_drops = ex.set_drops ? Array.from(ex.set_drops) : Array.from({ length: series }, () => null);
  if (kind === "drop" && previous !== "drop" && !set_drops[index]) {
    set_drops[index] = [{ weight: "", reps: Number(ex.reps) || 10 }];
  } else if (kind !== "drop" && previous === "drop") {
    set_drops[index] = null;
  }
  set_drops = set_drops.map((d, i) => (i >= series ? null : d));

  return {
    ...ex,
    set_kinds: kinds.every((k) => k === "normal") ? null : kinds,
    set_drops: set_drops.every((d) => d === null) ? null : set_drops,
  };
};

/** Cambia las series recortando el plan de tipos (nunca deja tipos de más). */
export const withSeries = (ex: GymExerciseEntry, series: number): GymExerciseEntry => {
  const next: GymExerciseEntry = { ...ex, series };
  if (ex.set_kinds) next.set_kinds = ex.set_kinds.slice(0, series);
  if (ex.set_drops) next.set_drops = ex.set_drops.slice(0, series);
  if (ex.set_targets) next.set_targets = ex.set_targets.slice(0, series);
  return next;
};

// ─── La tabla de series del editor, como la del entreno (`PlanEditorValues` en la app) ───────

export type SetTarget = { weight: string; reps: string };

const seriesOf = (ex: Pick<GymExerciseEntry, "series">) => Math.max(1, Number(ex.series) || 1);

/** Kilos y reps de la serie `index`: los suyos o, si todas son iguales, los del ejercicio. */
export const setTarget = (ex: GymExerciseEntry, index: number): SetTarget =>
  ex.set_targets?.[index] ?? { weight: String(ex.weight ?? ""), reps: repsText(ex.reps) };

/** Guarda las series: si todas son iguales, basta con los datos del ejercicio. */
const withTargets = (ex: GymExerciseEntry, targets: SetTarget[]): GymExerciseEntry => {
  const [first] = targets;
  const same = targets.every((t) => t.weight === first.weight && t.reps === first.reps);
  return { ...ex, series: targets.length, weight: first.weight, reps: first.reps as unknown as number, set_targets: same ? null : targets };
};

const targetsOf = (ex: GymExerciseEntry) => Array.from({ length: seriesOf(ex) }, (_, i) => setTarget(ex, i));

/** Cambia una serie y, con ella, las siguientes que llevaban lo mismo: se escribe una vez. */
export const withSetTarget = (ex: GymExerciseEntry, index: number, patch: Partial<SetTarget>): GymExerciseEntry => {
  const targets = targetsOf(ex);
  const before = targets[index];
  if (!before) return ex;
  for (let i = index; i < targets.length; i += 1) {
    const next = { ...targets[i] };
    for (const key of Object.keys(patch) as (keyof SetTarget)[]) {
      if (i > index && targets[i][key] !== before[key]) return withTargets(ex, targets);
      next[key] = patch[key] as string;
    }
    targets[i] = next;
  }
  return withTargets(ex, targets);
};

/** «Añadir serie»: una más, igual que la última. */
export const addRoutineSet = (ex: GymExerciseEntry): GymExerciseEntry => {
  const targets = targetsOf(ex);
  return targets.length >= 10 ? ex : withTargets(ex, [...targets, { ...targets[targets.length - 1] }]);
};

/** Quita la serie `index` con su tipo y sus bajadas (siempre queda una). */
export const removeRoutineSet = (ex: GymExerciseEntry, index: number): GymExerciseEntry => {
  const targets = targetsOf(ex);
  if (targets.length < 2 || !targets[index]) return ex;
  const without = <T,>(list: T[] | null | undefined) => (list ? list.filter((_, i) => i !== index) : list);
  const next = withTargets(ex, without(targets) as SetTarget[]);
  if (ex.set_kinds) next.set_kinds = without(ex.set_kinds);
  if (ex.set_drops) next.set_drops = without(ex.set_drops);
  return next;
};

// ─── Bajadas del dropset en el plan (set_drops) ─────────────────────────────

/** Bajadas de la serie `index` (null si la serie no es dropset o no llega hasta ahí). */
export const routineSetDrops = (ex: Pick<GymExerciseEntry, "set_drops">, index: number): WorkoutSetDrop[] | null =>
  ex.set_drops?.[index] ?? null;

/** Establece las bajadas de la serie `index`. Pasa null para quitar todas las bajadas de esa serie. */
export const withRoutineSetDrop = (ex: GymExerciseEntry, index: number, drops: WorkoutSetDrop[] | null): GymExerciseEntry => {
  const series = Math.max(1, Number(ex.series) || 1);
  const current = Array.from({ length: series }, (_, i) => ex.set_drops?.[i] ?? null);
  current[index] = drops;
  return { ...ex, set_drops: current.every((d) => d === null) ? null : current };
};

/** Añade una bajada vacía a la serie `index` (peso vacío, reps iguales a las de la serie principal). */
export const addRoutineSetDrop = (ex: GymExerciseEntry, index: number): GymExerciseEntry => {
  const series = Math.max(1, Number(ex.series) || 1);
  const current = Array.from({ length: series }, (_, i) => ex.set_drops?.[i] ?? null);
  const baseReps = Number(ex.reps) || 10;
  current[index] = [...(current[index] ?? []), { weight: "", reps: baseReps }];
  return { ...ex, set_drops: current };
};

/** Quita la bajada `dropIndex` de la serie `index`. */
export const removeRoutineSetDrop = (ex: GymExerciseEntry, index: number, dropIndex: number): GymExerciseEntry => {
  const series = Math.max(1, Number(ex.series) || 1);
  const current = Array.from({ length: series }, (_, i) => ex.set_drops?.[i] ?? null);
  if (!current[index]) return ex;
  const next = current[index].filter((_, i) => i !== dropIndex);
  current[index] = next.length > 0 ? next : null;
  return { ...ex, set_drops: current.every((d) => d === null) ? null : current };
};

/** Actualiza una bajada de la serie `index`. */
export const updateRoutineSetDrop = (
  ex: GymExerciseEntry,
  index: number,
  dropIndex: number,
  patch: Partial<WorkoutSetDrop>,
): GymExerciseEntry => {
  const series = Math.max(1, Number(ex.series) || 1);
  const current = Array.from({ length: series }, (_, i) => ex.set_drops?.[i] ?? null);
  if (!current[index] || dropIndex < 0 || dropIndex >= current[index].length) return ex;
  current[index] = current[index].map((drop, i) => (i === dropIndex ? { ...drop, ...patch } : drop));
  return { ...ex, set_drops: current };
};
