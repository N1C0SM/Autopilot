import { LEVELS, strengthLevel } from "@/shared/lib/habit";
import { musclesForExercise } from "@/shared/lib/muscleMapping";

/** Los cinco niveles en los tonos de la app: tierra, piedra, arena, oliva y oliva claro (`MuscleRank` en la app). */
export const RANK_COLORS = ["#9E775A", "#ADA896", "#DCBF72", "#869A50", "#C2D193"];
export const RANK_NAMES = LEVELS.map((level) => level.name);
export type MuscleRanks = Record<string, number>;

interface Mark { date: string; bestEstimated1RmKg: number | null; topReps?: number }

/**
 * Nivel de cada músculo (0 Bronce … 4 Diamante): el mejor de sus ejercicios contra tu primera marca. Sin kilos cuentan las
 * repeticiones (con la misma fórmula del 1RM). Todo músculo que trabajas está al menos en Bronce, también los que ayudan.
 */
export function muscleRanks(history: Record<string, Mark[]>): MuscleRanks {
  const out: MuscleRanks = {};
  for (const [name, list] of Object.entries(history)) {
    if (!list.length) continue;
    const days = [...list].sort((a, b) => a.date.localeCompare(b.date));
    const kilos = days.flatMap((e) => (e.bestEstimated1RmKg === null ? [] : [e.bestEstimated1RmKg]));
    const marks = kilos.length ? kilos : days.flatMap((e) => (e.topReps ? [1 + e.topReps / 30] : []));
    const level = marks.length ? strengthLevel(marks[0], Math.max(...marks))?.index ?? 0 : 0;
    const { primary, synergists } = musclesForExercise(name);
    for (const muscle of primary) out[muscle] = Math.max(out[muscle] ?? 0, level);
    for (const muscle of synergists) out[muscle] = out[muscle] ?? 0;
  }
  return out;
}

/** El nivel general: la media de los músculos. */
export const overallRank = (ranks: MuscleRanks): number | null => {
  const values = Object.values(ranks);
  return values.length ? Math.round(values.reduce((sum, value) => sum + value, 0) / values.length) : null;
};
