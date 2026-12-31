import { habitStreak } from "@/shared/lib/habit";
import { isWorkoutSetWarmup } from "@/shared/lib/workoutSet";
import { parsePositiveWeight } from "@/shared/lib/weight";

export interface WorkoutLogRecord {
  exercise_name: string;
  /** Id de la biblioteca cuando la fila lo guarda: resuelve el nombre actual tras un renombre. */
  exercise_id?: string | null;
  logged_at: string;
  sets_completed: unknown;
}

export interface ExerciseHistoryEntry {
  date: string;
  sessionLabel: string;
  volumeKg: number;
  bestEstimated1RmKg: number | null;
  completedSets: number;
  loadedSets: number;
  reps: number;
  /** Más repeticiones en una serie: el récord de lo que se hace sin kilos. */
  topReps?: number;
  /** El peso más alto que moviste ese día, aunque no sea tu mejor serie calculada. */
  topKg?: number;
  bestSetLabel: string | null;
}

const parsePositiveNumber = (value: unknown): number | null => {
  if (typeof value !== "number" && typeof value !== "string") return null;
  const normalized = typeof value === "string" ? value.trim().replace(",", ".") : value;
  if (normalized === "") return null;
  const parsed = Number(normalized);
  return Number.isFinite(parsed) && parsed > 0 ? parsed : null;
};

export function buildExerciseHistory(logs: WorkoutLogRecord[]): Record<string, ExerciseHistoryEntry[]> {
  const grouped: Record<string, Record<string, ExerciseHistoryEntry>> = {};

  for (const log of logs) {
    if (!log.exercise_name || !/^\d{4}-\d{2}-\d{2}$/.test(log.logged_at) || !Array.isArray(log.sets_completed)) continue;

    // Las series de calentamiento se guardan (el registro es honesto) pero no
    // cuentan en volumen, 1RM ni series completadas. Los registros antiguos sin
    // el campo `isWarmup` entran como series de trabajo normales.
    const sets = log.sets_completed.filter((set): set is Record<string, unknown> =>
      typeof set === "object" && set !== null && !Array.isArray(set)
      && set.done === true && !isWorkoutSetWarmup(set),
    );
    const validSets = sets.flatMap((set) => {
      const reps = parsePositiveNumber(set.reps);
      if (reps === null) return [];
      return [{ reps, weight: parsePositiveWeight(set.weight) }];
    });
    if (validSets.length === 0) continue;

    const weightedSets = validSets.filter((set): set is typeof set & { weight: number } => set.weight !== null);
    const volumeKg = weightedSets.reduce((sum, set) => sum + set.weight * set.reps, 0);
    const bestSet = weightedSets.reduce<{ weight: number; reps: number; estimated1Rm: number } | null>((best, set) => {
      const estimated1Rm = set.weight * (1 + set.reps / 30);
      return !best || estimated1Rm > best.estimated1Rm
        ? { weight: set.weight, reps: set.reps, estimated1Rm }
        : best;
    }, null);

    const entry: ExerciseHistoryEntry = {
      date: log.logged_at,
      sessionLabel: new Date(`${log.logged_at}T12:00:00`).toLocaleDateString("es-ES", {
        day: "numeric",
        month: "short",
      }),
      volumeKg,
      bestEstimated1RmKg: bestSet ? Math.round(bestSet.estimated1Rm * 10) / 10 : null,
      completedSets: validSets.length,
      loadedSets: weightedSets.length,
      reps: validSets.reduce((sum, set) => sum + set.reps, 0),
      topReps: Math.max(...validSets.map((set) => set.reps)),
      topKg: Math.max(0, ...weightedSets.map((set) => set.weight)),
      bestSetLabel: bestSet ? `${bestSet.weight.toLocaleString("es-ES")} kg × ${bestSet.reps}` : null,
    };

    grouped[log.exercise_name] ??= {};
    const existing = grouped[log.exercise_name][log.logged_at];
    if (existing) {
      existing.volumeKg += entry.volumeKg;
      existing.completedSets += entry.completedSets;
      existing.loadedSets += entry.loadedSets;
      existing.reps += entry.reps;
      existing.topReps = Math.max(existing.topReps ?? 0, entry.topReps ?? 0);
      existing.topKg = Math.max(existing.topKg ?? 0, entry.topKg ?? 0);
      if (
        entry.bestEstimated1RmKg !== null
        && (existing.bestEstimated1RmKg === null || entry.bestEstimated1RmKg > existing.bestEstimated1RmKg)
      ) {
        existing.bestEstimated1RmKg = entry.bestEstimated1RmKg;
        existing.bestSetLabel = entry.bestSetLabel;
      }
    } else {
      grouped[log.exercise_name][log.logged_at] = entry;
    }
  }

  return Object.fromEntries(
    Object.entries(grouped).map(([name, entries]) => [
      name,
      Object.values(entries).sort((a, b) => a.date.localeCompare(b.date)),
    ]),
  );
}

export interface WeekSummary {
  /** Lunes de la semana (YYYY-MM-DD, hora local). */
  weekStart: string;
  volumeKg: number;
  sessions: number;
}

export interface TrainingOverview {
  weeks: WeekSummary[];
  /** Días distintos con al menos una serie, en todo el historial. */
  totalSessions: number;
  /** Volumen de las últimas 4 semanas (incluida la actual). */
  last4WeeksVolumeKg: number;
  /** Semanas seguidas con al menos un entreno, contando hacia atrás desde la actual (o la anterior si esta aún no tiene). */
  streakWeeks: number;
}

const toLocalDate = (date: Date) =>
  `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, "0")}-${String(date.getDate()).padStart(2, "0")}`;

const mondayOf = (date: Date) => {
  const monday = new Date(date.getFullYear(), date.getMonth(), date.getDate());
  monday.setDate(monday.getDate() - ((monday.getDay() + 6) % 7));
  return monday;
};

/** Resumen semanal de todo el entrenamiento (como el panel de Hevy): volumen y sesiones por semana. */
export function buildTrainingOverview(
  history: Record<string, ExerciseHistoryEntry[]>,
  weeksBack = 8,
  now: Date = new Date(),
): TrainingOverview {
  const volumeByDay = new Map<string, number>();
  for (const entries of Object.values(history)) {
    for (const entry of entries) {
      const day = entry.date.slice(0, 10);
      volumeByDay.set(day, (volumeByDay.get(day) || 0) + (entry.volumeKg || 0));
    }
  }

  const currentMonday = mondayOf(now);
  const weeks: WeekSummary[] = [];
  for (let i = weeksBack - 1; i >= 0; i--) {
    const start = new Date(currentMonday);
    start.setDate(start.getDate() - i * 7);
    weeks.push({ weekStart: toLocalDate(start), volumeKg: 0, sessions: 0 });
  }
  const weekIndex = new Map(weeks.map((week, i) => [week.weekStart, i]));
  volumeByDay.forEach((volume, day) => {
    const [y, m, d] = day.split("-").map(Number);
    const key = toLocalDate(mondayOf(new Date(y, m - 1, d)));
    const i = weekIndex.get(key);
    if (i !== undefined) {
      weeks[i].volumeKg += volume;
      weeks[i].sessions += 1;
    }
  });

  // La misma regla que Hoy y la app, con el comodín del mes.
  const streakWeeks = habitStreak(volumeByDay.keys(), now).weeks;

  return {
    weeks: weeks.map((week) => ({ ...week, volumeKg: Math.round(week.volumeKg) })),
    totalSessions: volumeByDay.size,
    last4WeeksVolumeKg: Math.round(weeks.slice(-4).reduce((total, week) => total + week.volumeKg, 0)),
    streakWeeks,
  };
}

export interface ExerciseRecordSummary {
  /** Mejor serie del ejercicio (por 1RM estimado), p. ej. «80 kg × 8»; sin kilos, «12 reps». */
  label: string | null;
  /** Kg que ha subido la mejor serie desde la primera sesión con peso; null si no ha subido. */
  gainKg: number | null;
}

// La etiqueta lleva coma decimal («62,5 kg × 5»): se lee como 62.5, no como 62 (igual que `bestKg` en la app).
const setWeightKg = (entry: ExerciseHistoryEntry) => (entry.bestSetLabel ? Number.parseFloat(entry.bestSetLabel.replace(",", ".")) : Number.NaN);

/** Récord del ejercicio y su subida en kg, solo con series reales (Progreso → «Tu fuerza»). */
export function exerciseRecord(entries: ExerciseHistoryEntry[]): ExerciseRecordSummary {
  const sorted = [...entries].sort((a, b) => a.date.localeCompare(b.date));
  const weighted = sorted.filter((entry) => entry.bestEstimated1RmKg !== null && Number.isFinite(setWeightKg(entry)));
  if (weighted.length === 0) {
    const reps = Math.max(0, ...sorted.map((entry) => entry.topReps ?? 0));
    return { label: reps > 0 ? `${reps} reps` : null, gainKg: null };
  }
  const best = weighted.reduce((top, entry) => ((entry.bestEstimated1RmKg ?? 0) > (top.bestEstimated1RmKg ?? 0) ? entry : top));
  const gain = Math.round((setWeightKg(best) - setWeightKg(weighted[0])) * 10) / 10;
  return { label: best.bestSetLabel, gainKg: best !== weighted[0] && gain > 0 ? gain : null };
}
