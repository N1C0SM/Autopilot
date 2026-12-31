import { useEffect, useState } from "react";
import { markAchievementsSeen } from "@/app/components/habit/achievementsSeen";
import { saveOwnedAchievements } from "@/shared/lib/rewards";
import { loadChallenges, saveChallenges } from "@/app/components/habit/useChallenges";
import { challengeMedal, settleChallenges } from "@/shared/lib/challenges";
import { supabase } from "@/shared/integrations/supabase/client";
import { buildExerciseHistory, type WorkoutLogRecord } from "@/shared/lib/workoutMetrics";
import type { ReviewExercise } from "@/shared/lib/workoutReview";
import { workoutWins, type WorkoutWins } from "@/shared/lib/workoutWins";

/** Al terminar: récords, niveles y logros de este entreno contra tu historial. `null` mientras llega o sin red. */
export function useWorkoutWins(userId: string, date: string, current: ReviewExercise[], open: boolean): WorkoutWins | null {
  const [wins, setWins] = useState<WorkoutWins | null>(null);
  const mine = JSON.stringify(current);
  useEffect(() => {
    if (!open) { setWins(null); return; }
    let active = true;
    void supabase.from("workout_logs").select("exercise_name, logged_at, sets_completed").eq("user_id", userId)
      .order("logged_at", { ascending: false }).limit(2000)
      .then(async ({ data, error }) => {
        if (!active || error || !data) return;
        const now = (JSON.parse(mine) as ReviewExercise[]).filter((e) => e.sets.some((set) => set.done));
        const names = new Set(now.map((e) => e.name));
        // Lo de hoy ya puede estar guardado: se aparta para comparar con lo de antes.
        const old = (data as WorkoutLogRecord[]).filter((row) => row.logged_at.slice(0, 10) !== date || !names.has(row.exercise_name));
        const after = buildExerciseHistory([...old, ...now.map((e) => ({ exercise_name: e.name, logged_at: date, sets_completed: e.sets }))]);
        const found = workoutWins(buildExerciseHistory(old), after, date);
        markAchievementsSeen(userId, found.achievements.map((a) => a.id));
        saveOwnedAchievements(userId, found.achievements.map((a) => a.id));
        // Tus retos conseguidos hoy, los primeros.
        const { list, fresh } = settleChallenges(await loadChallenges(userId), after, date);
        if (fresh.length) saveChallenges(userId, list);
        found.achievements.unshift(...fresh.map(challengeMedal));
        if (!active) return;
        setWins(found);
      });
    return () => { active = false; };
  }, [userId, date, mine, open]);
  return wins;
}
