import { supabase } from "@/shared/integrations/supabase/client";
import { planOf } from "@/shared/lib/myRoutines";
import { addExerciseLoad } from "@/shared/lib/muscleMapping";
import { buildRecentSessions, calendarPlans, type SessionLogRow } from "@/shared/lib/recentSessions";
import { buildExerciseHistory } from "@/shared/lib/workoutMetrics";
import { workoutWins } from "@/shared/lib/workoutWins";
import { workoutCards, type WorkoutCard } from "@/app/components/dashboard/WorkoutStoryShare";

/** El carrusel de tu último entreno, el mismo que salió al terminarlo (`ChatDraft.lastWorkout` en la app): resumen, lo conseguido, músculos, kilos y ejercicios. */
export async function lastWorkoutCards(userId: string): Promise<WorkoutCard[] | null> {
  const [{ data, error }, plans] = await Promise.all([
    supabase.from("workout_logs").select("exercise_name, day_label, logged_at, sets_completed").eq("user_id", userId)
      .order("logged_at", { ascending: false }).order("created_at", { ascending: true }).limit(2000), planOf(userId)]);
  if (error) throw error;
  const rows = (data ?? []) as SessionLogRow[];
  const [last] = buildRecentSessions(rows, calendarPlans(plans), 1);
  if (!last) return null;
  const names = new Set(last.exercises.map((e) => e.name)), counts: Record<string, number> = {};
  const groups = new Map(plans.flatMap((plan) => plan.exercises ?? []).map((e) => [e.name, e.muscle_group]));
  for (const e of last.exercises) addExerciseLoad(counts, e.name, groups.get(e.name), e.sets);
  const before = rows.filter((row) => row.logged_at.slice(0, 10) !== last.date || !names.has(row.exercise_name));
  const wins = workoutWins(buildExerciseHistory(before), buildExerciseHistory(rows), last.date);
  return workoutCards({
    title: last.title, volumeKg: last.volumeKg, sets: last.sets, exercises: last.exercises.length, muscles: Object.keys(counts), muscleSetCounts: counts, wins,
    lines: last.exercises.map((e) => ({ text: e.name, detail: e.best, sets: e.sets })),
  });
}
