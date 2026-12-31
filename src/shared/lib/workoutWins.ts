import { longestStreak, strengthLevel, unlockedAchievements, type HabitAchievement, type HabitStats } from "@/shared/lib/habit";
import { muscleRanks } from "@/shared/lib/muscleRanks";
import type { ExerciseHistoryEntry } from "@/shared/lib/workoutMetrics";

type History = Record<string, ExerciseHistoryEntry[]>;
export interface WinRecord { name: string; value: string; before: string }
/** Lo que has conseguido en este entreno (`WorkoutWins` en la app). */
export interface WorkoutWins { records: WinRecord[]; levels: Array<{ muscle: string; level: number }>; achievements: HabitAchievement[] }

const statsOf = (history: History): HabitStats => {
  const entries = Object.values(history).flat();
  const days = new Set(entries.map((e) => e.date.slice(0, 10)));
  const levels = Object.values(history).flatMap((list) => {
    const marks = [...list].sort((a, b) => a.date.localeCompare(b.date)).flatMap((e) => (e.bestEstimated1RmKg === null ? [] : [e.bestEstimated1RmKg]));
    return marks.length > 1 ? [strengthLevel(marks[0], Math.max(...marks))?.index ?? -1] : [];
  });
  return { sessions: days.size, volumeKg: entries.reduce((sum, e) => sum + e.volumeKg, 0), longestStreak: longestStreak(days), bestLevel: Math.max(-1, ...levels) };
};
const repsText = (n: number) => `${n} ${n === 1 ? "rep" : "reps"}`;

/** Récords (tres como mucho, los que más suben), músculos que suben de nivel y logros: comparando tu historial con y sin este entreno. */
export function workoutWins(before: History, after: History, today: string): WorkoutWins {
  const records: Array<WinRecord & { gain: number }> = [];
  for (const [name, list] of Object.entries(after)) {
    const now = list.find((e) => e.date.slice(0, 10) === today), old = before[name];
    if (!now || !old?.length) continue;
    const top = old.reduce((a, b) => ((b.bestEstimated1RmKg ?? 0) > (a.bestEstimated1RmKg ?? 0) ? b : a));
    if (now.bestEstimated1RmKg !== null && now.bestSetLabel) {
      if (top.bestEstimated1RmKg && top.bestSetLabel && now.bestEstimated1RmKg > top.bestEstimated1RmKg) {
        records.push({ name, value: now.bestSetLabel, before: top.bestSetLabel, gain: now.bestEstimated1RmKg / top.bestEstimated1RmKg });
      }
    } else if (old.every((e) => e.bestEstimated1RmKg === null)) {
      const most = Math.max(...old.map((e) => e.topReps ?? 0));
      if (most > 0 && (now.topReps ?? 0) > most) records.push({ name, value: repsText(now.topReps ?? 0), before: repsText(most), gain: (now.topReps ?? 0) / most });
    }
  }
  const was = muscleRanks(before), is = muscleRanks(after);
  const levels = Object.keys(is).filter((m) => m in was && is[m] > was[m]).map((muscle) => ({ muscle, level: is[muscle] }))
    .sort((a, b) => b.level - a.level || a.muscle.localeCompare(b.muscle)).slice(0, 2);
  const had = new Set(unlockedAchievements(statsOf(before)).map((a) => a.id));
  return {
    records: records.sort((a, b) => b.gain - a.gain || a.name.localeCompare(b.name)).slice(0, 3).map(({ name, value, before: old }) => ({ name, value, before: old })),
    levels, achievements: unlockedAchievements(statsOf(after)).filter((a) => !had.has(a.id)),
  };
}
