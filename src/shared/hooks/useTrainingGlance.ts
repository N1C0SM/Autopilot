import { useEffect, useState } from "react";
import { supabase } from "@/shared/integrations/supabase/client";
import { mondayKey, toYmd } from "@/shared/lib/habit";
import { buildExerciseHistory, type WorkoutLogRecord } from "@/shared/lib/workoutMetrics";

export interface TrainingGlance {
  /** Kilos de la semana en curso. */
  weekKg: number;
  /** Series hechas esta semana. */
  weekSets: number;
  /** Último peso de trabajo de cada ejercicio, el de su mejor serie. */
  lastKg: Record<string, string>;
  /** Kilos por día y ejercicio: con ellos se busca la última vez de una sesión. */
  byDay: Record<string, Record<string, number>>;
}

/** Los registros de las últimas ocho semanas, resumidos (`TrainingGlance` en la app). */
export function summarizeLogs(logs: WorkoutLogRecord[], now = new Date()): TrainingGlance {
  const glance: TrainingGlance = { weekKg: 0, weekSets: 0, lastKg: {}, byDay: {} };
  const week = mondayKey(toYmd(now));
  for (const [name, entries] of Object.entries(buildExerciseHistory(logs))) {
    let latest = "";
    for (const entry of entries) {
      const day = entry.date.slice(0, 10);
      if (mondayKey(day) === week) { glance.weekKg += entry.volumeKg; glance.weekSets += entry.completedSets; }
      (glance.byDay[day] ??= {})[name] = entry.volumeKg;
      if (entry.bestSetLabel && day >= latest) { latest = day; glance.lastKg[name] = entry.bestSetLabel.split(/\s*×/)[0]; }
    }
  }
  return glance;
}

/** La última vez que se hizo la sesión: el día más reciente con al menos la mitad de sus ejercicios. */
export function lastSession(glance: TrainingGlance, names: string[]): { day: string; kg: number } | null {
  if (!names.length) return null;
  const day = Object.keys(glance.byDay).filter((d) => names.filter((n) => n in glance.byDay[d]).length * 2 >= names.length).sort().pop();
  if (!day) return null;
  const kg = names.reduce((sum, name) => sum + (glance.byDay[day][name] ?? 0), 0);
  return kg > 0 ? { day, kg } : null;
}

export function useTrainingGlance(userId?: string, refreshKey?: unknown) {
  const [glance, setGlance] = useState<TrainingGlance | null>(null);
  useEffect(() => {
    if (!userId) return;
    let active = true;
    const since = toYmd(new Date(Date.now() - 56 * 864e5));
    void supabase.from("workout_logs").select("exercise_name, logged_at, sets_completed")
      .eq("user_id", userId).gte("logged_at", since).order("logged_at", { ascending: false }).limit(500)
      .then(({ data, error }) => { if (active && !error) setGlance(summarizeLogs((data ?? []) as WorkoutLogRecord[])); });
    return () => { active = false; };
  }, [userId, refreshKey]);
  return glance;
}
