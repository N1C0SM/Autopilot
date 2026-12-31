import { LEVELS, strengthLevel } from "@/shared/lib/habit";
import { musclesForExercise } from "@/shared/lib/muscleMapping";

/** Los cinco niveles en los tonos de la app: tierra, piedra, arena, oliva y oliva claro (`MuscleRank` en la app). */
export const RANK_COLORS = ["#9E775A", "#ADA896", "#66743C", "#95A85A", "#CBDAA0"];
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

/** Lo que falta para el siguiente nivel de un músculo, con el ejercicio que más cerca está (`HabitProgress.Step` en la app). */
export interface MuscleStep { level: number; progress: number; exercise: string | null; text: string }
export function muscleSteps(history: Record<string, Mark[]>): Record<string, MuscleStep> {
  const out: Record<string, MuscleStep> = {};
  const names = Object.keys(history).sort();
  for (const name of names) {
    const days = [...history[name]].sort((a, b) => a.date.localeCompare(b.date));
    if (!days.length) continue;
    const kilos = days.flatMap((e) => (e.bestEstimated1RmKg === null ? [] : [e.bestEstimated1RmKg]));
    const marks = kilos.length ? kilos : days.flatMap((e) => (e.topReps ? [1 + e.topReps / 30] : []));
    const level = marks.length ? strengthLevel(marks[0], Math.max(...marks)) : null;
    const { primary, synergists } = musclesForExercise(name);
    if (level) {
      let missing = "";
      if (level.next) {
        const reps = Math.max(1, Math.ceil((marks[0] * LEVELS[level.index + 1].ratio - Math.max(...marks)) * 30 - 1e-6));
        missing = kilos.length ? `${String(level.remainingKg).replace(".", ",")} kg` : `${reps} ${reps === 1 ? "repetición" : "repeticiones"}`;
      }
      const step = { level: level.index, progress: level.progress, exercise: name, text: level.next ? `A ${missing} de ${level.next} en ${name}` : `Lo máximo, en ${name}` };
      for (const muscle of primary) {
        const best = out[muscle];
        if (!best?.exercise || step.level > best.level || (step.level === best.level && step.progress > best.progress)) out[muscle] = step;
      }
    }
    for (const muscle of [...primary, ...synergists]) out[muscle] ??= { level: 0, progress: 0, exercise: null, text: "Entrénalo directo para subir" };
  }
  return out;
}

/** El nivel general: la media de los músculos. */
export const overallRank = (ranks: MuscleRanks): number | null => {
  const values = Object.values(ranks);
  return values.length ? Math.round(values.reduce((sum, value) => sum + value, 0) / values.length) : null;
};
