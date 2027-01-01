import { routineSessions } from "@/shared/lib/routineOrder";
import { sessionName } from "@/shared/lib/sessionSummary";
import { formatTrainingTitle } from "@/shared/lib/trainingDisplay";
import type { DayPlan } from "@/shared/types/training";
import { isWorkoutSetWarmup, workoutSetVolume, type WorkoutSetDrop } from "@/shared/lib/workoutSet";

export interface SessionLogRow { exercise_name: string; day_label: string; logged_at: string; sets_completed: unknown }
export interface RecentExercise { name: string; sets: number; best: string }
export interface RecentSession { key: string; date: string; title: string; volumeKg: number; sets: number; exercises: RecentExercise[] }

/** Las sesiones de la rutina con su nombre, para ponérselo a cada entreno del calendario. */
export const calendarPlans = (plans: DayPlan[]) => routineSessions(plans).map((plan) => ({
  day: plan.day,
  name: plan.day_title?.trim() || sessionName(plan.type === "gimnasio" ? formatTrainingTitle(plan.routine_name, plan.muscle_focus) || "Entrenamiento" : plan.sport || "Actividad"),
  exercises: (plan.exercises ?? []).map((exercise) => exercise.name),
}));

type LoggedSet = { reps: number; weight: string; done?: boolean; isWarmup?: unknown; drops?: WorkoutSetDrop[] };
const kilos = (text: unknown) => Number(String(text ?? "").replace(",", ".")) || 0;

/**
 * Los últimos entrenos, del más nuevo al más viejo, tal y como se hicieron. El nombre es el de la sesión de la rutina
 * con la que comparte al menos la mitad de los ejercicios (a igualdad, la del día con que se guardó); si no hay ninguna, «Entreno». Es `RecentSession.build` en la app: cambia los dos a la vez.
 */
export function buildRecentSessions(rows: SessionLogRow[], plans: { day?: string; name: string; exercises: string[] }[], limit = 3): RecentSession[] {
  const groups = new Map<string, SessionLogRow[]>();
  for (const row of rows) {
    const date = String(row.logged_at ?? "").slice(0, 10);
    if (!row.exercise_name || date.length !== 10) continue;
    const key = `${date}|${row.day_label ?? ""}`;
    groups.set(key, [...(groups.get(key) ?? []), row]);
  }
  const sessions: RecentSession[] = [];
  for (const [key, logs] of groups) {
    const exercises: RecentExercise[] = [];
    let volumeKg = 0, sets = 0;
    for (const log of logs) {
      const done = (Array.isArray(log.sets_completed) ? log.sets_completed as LoggedSet[] : []).filter((set) => set?.done === true && !isWorkoutSetWarmup(set));
      if (!done.length) continue;
      sets += done.length;
      volumeKg += done.reduce((total, set) => total + workoutSetVolume({ ...set, weight: String(set.weight ?? ""), reps: Number(set.reps) || 0 }), 0);
      const best = done.reduce((top, set) => kilos(set.weight) > kilos(top.weight) || (kilos(set.weight) === kilos(top.weight) && set.reps > top.reps) ? set : top);
      const kg = kilos(best.weight);
      exercises.push({ name: log.exercise_name, sets: done.length, best: kg > 0 ? `${kg.toLocaleString("es-ES", { maximumFractionDigits: 1 })}\u00a0kg\u00a0×\u00a0${best.reps}` : `${best.reps}\u00a0reps` });
    }
    if (!exercises.length) continue;
    const names = new Set(exercises.map((exercise) => exercise.name));
    const match = plans.map((plan) => ({ plan, shared: plan.exercises.filter((name) => names.has(name)).length }))
      .sort((a, b) => b.shared - a.shared || Number(b.plan.day === key.slice(11)) - Number(a.plan.day === key.slice(11)))[0];
    sessions.push({ key, date: key.slice(0, 10), title: match && match.shared * 2 >= names.size ? match.plan.name : "Entreno", volumeKg, sets, exercises });
  }
  return sessions.sort((a, b) => b.date.localeCompare(a.date)).slice(0, limit);
}

/** «Hoy», «Ayer» o «Lunes 21 dic». */
export function sessionDay(date: string, now: Date = new Date()): string {
  const day = new Date(`${date}T12:00:00`), today = new Date(now.getFullYear(), now.getMonth(), now.getDate(), 12);
  const ago = Math.round((today.getTime() - day.getTime()) / 86_400_000);
  if (ago === 0) return "Hoy";
  if (ago === 1) return "Ayer";
  const text = `${day.toLocaleDateString("es-ES", { weekday: "long" })} ${day.getDate()} ${day.toLocaleDateString("es-ES", { month: "short" }).replace(".", "")}`;
  return text[0].toUpperCase() + text.slice(1);
}
