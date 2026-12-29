import { LEVELS, strengthLevel } from "@/shared/lib/habit";
import { musclesForExercise } from "@/shared/lib/muscleMapping";

/** Los colores de los cinco niveles, como medallas (`MuscleRank` en la app). */
export const RANK_COLORS = ["#BF7D52", "#C2C7CF", "#F2BA45", "#66C2B8", "#73A8FA"];
export const RANK_NAMES = LEVELS.map((level) => level.name);
export type MuscleRanks = Record<string, number>;

/** Nivel de cada músculo (0 Bronce … 4 Diamante): el mejor de sus ejercicios. */
export function muscleRanks(history: Record<string, { date: string; bestEstimated1RmKg: number | null }[]>): MuscleRanks {
  const out: MuscleRanks = {};
  for (const [name, list] of Object.entries(history)) {
    const marks = [...list].sort((a, b) => a.date.localeCompare(b.date)).flatMap((e) => (e.bestEstimated1RmKg === null ? [] : [e.bestEstimated1RmKg]));
    const level = marks.length ? strengthLevel(marks[0], Math.max(...marks)) : null;
    if (!level) continue;
    for (const muscle of musclesForExercise(name).primary) out[muscle] = Math.max(out[muscle] ?? 0, level.index);
  }
  return out;
}

/** El nivel general: la media de los músculos. */
export const overallRank = (ranks: MuscleRanks): number | null => {
  const values = Object.values(ranks);
  return values.length ? Math.round(values.reduce((sum, value) => sum + value, 0) / values.length) : null;
};
