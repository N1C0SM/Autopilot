import type { DayPlan } from "@/shared/types/training";

/**
 * Orden de la rutina. El plan guarda cada sesión con un día de la semana como clave
 * (`DayPlan.day`), pero esa clave solo fija el ORDEN: cualquier sesión se puede hacer
 * cualquier día. `day_completions.day_label` guarda la sesión hecha y `completed_at`
 * el día real, así que la siguiente sesión sale de lo hecho esta semana.
 * Es `RoutineOrder` en la app nativa (`native/Autopilot/Core/Training.swift`).
 */
export const ROUTINE_KEYS = ["Lunes", "Martes", "Miércoles", "Jueves", "Viernes", "Sábado", "Domingo"];

const isSession = (plan: DayPlan) => plan.type === "gimnasio" || plan.type === "actividad";

/** Día siguiente en el calendario semanal; domingo vuelve a lunes. */
export function nextRoutineDay(day: string): string | null {
  const index = ROUTINE_KEYS.indexOf(day);
  return index < 0 ? null : ROUTINE_KEYS[(index + 1) % ROUTINE_KEYS.length];
}

/** Sesiones del plan (gimnasio o actividad) en el orden de la rutina, sin días vacíos. */
export function routineSessions(plans: readonly DayPlan[]): DayPlan[] {
  return ROUTINE_KEYS.flatMap((key) => {
    const plan = plans.find((candidate) => candidate.day === key && isSession(candidate));
    return plan ? [plan] : [];
  });
}

/**
 * Día de descanso explícito en la distribución semanal. Se usa solo para avisar antes de iniciar
 * un entreno vacío: una semana sin sesiones no se interpreta como una semana entera de descansos.
 */
export function isScheduledRestDay(plans: readonly DayPlan[], day: string): boolean {
  const hasPlannedTraining = plans.some((plan) =>
    plan.type === "actividad" || (plan.type === "gimnasio" && (plan.exercises?.length ?? 0) > 0),
  );
  if (!hasPlannedTraining) return false;
  return !plans.some((plan) =>
    plan.day === day
    && (plan.type === "actividad" || (plan.type === "gimnasio" && (plan.exercises?.length ?? 0) > 0)),
  );
}

/** La siguiente sesión: la primera de la rutina que aún no se ha hecho esta semana (null si están todas). */
export function nextPendingSession(sessions: readonly DayPlan[], doneThisWeek: readonly string[]): DayPlan | null {
  return sessions.find((session) => !doneThisWeek.includes(session.day)) ?? null;
}

/** Sesiones de la rutina hechas esta semana (cada una cuenta una vez). */
export function doneSessionCount(sessions: readonly DayPlan[], doneThisWeek: readonly string[]): number {
  return sessions.filter((session) => doneThisWeek.includes(session.day)).length;
}
