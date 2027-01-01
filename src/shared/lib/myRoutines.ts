import { supabase } from "@/shared/integrations/supabase/client";
import { fetchLibrary, groupLibrary, planRoutineName, type LibraryRoutine } from "@/shared/lib/routineLibrary";
import { routineSessions } from "@/shared/lib/routineOrder";
import { routinePrint } from "@/shared/lib/routineShares";
import type { DayPlan } from "@/shared/types/training";

export const planOf = async (userId: string): Promise<DayPlan[]> => {
  const { data } = await supabase.from("training_plan").select("workouts_json").eq("user_id", userId).maybeSingle();
  return Array.isArray(data?.workouts_json) ? data.workouts_json as unknown as DayPlan[] : [];
};
/** Las de tu semana y las guardadas, sin repetir. */
export async function myRoutines(userId: string): Promise<LibraryRoutine[]> {
  const [library, plans] = await Promise.all([fetchLibrary(supabase as unknown as Parameters<typeof fetchLibrary>[0], userId), planOf(userId)]);
  const seen = new Set<string>();
  const week = routineSessions(plans).filter((p) => p.type === "gimnasio" && p.exercises?.length);
  // Las sesiones del autopiloto (sin `routine_id`) son días de una misma rutina, como en Mis rutinas.
  const auto = week.filter((p) => !p.routine_id).map((p) => ({ ...p, day_title: p.day_title?.trim() || p.routine_name?.trim() || undefined }));
  const own = auto.length ? [{ id: "", name: planRoutineName(auto.map((p) => p.day_title ?? "")), sessions: auto }] : [];
  return [...own, ...groupLibrary(week.filter((p) => p.routine_id)), ...library.routines].filter((routine) => {
    const print = routinePrint(routine.sessions);
    return !!print && !seen.has(print) && !!seen.add(print);
  });
}
