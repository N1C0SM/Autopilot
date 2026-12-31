import type { DayPlan } from "@/shared/types/training";
import type { LibraryRoutine } from "@/shared/lib/routineLibrary";

/** Pasar rutinas a un amigo (`RoutineShare` en la app). Migración `20261231120000_share_routines.sql`. */
export type SharedRoutine = { id: string; from_name: string; name: string; days: DayPlan[]; cover_url: string | null };
type Client = { rpc: (name: string, args?: Record<string, unknown>) => PromiseLike<{ data: unknown; error: { message?: string } | null }> };

/** Lo que te han pasado; null mientras la función no exista en la base (no se ofrece compartir). */
export async function fetchSharedRoutines(client: Client): Promise<SharedRoutine[] | null> {
  const { data, error } = await client.rpc("my_shared_routines");
  return error || !Array.isArray(data) ? null : (data as SharedRoutine[]);
}

export async function shareRoutine(client: Client, friend: string, routine: LibraryRoutine): Promise<boolean> {
  const { error } = await client.rpc("share_routine", {
    _friend: friend, _name: routine.name, _days: routine.sessions,
    _cover: routine.sessions.find((session) => session.cover_url)?.cover_url ?? null,
  });
  return !error;
}

export const dismissShared = (client: Client, id: string) => client.rpc("dismiss_shared_routine", { _id: id });

type Printable = { exercises?: { name: string; series?: number | string; reps?: number | string }[] };
/**
 * La huella de una rutina: sus sesiones con sus ejercicios, series y repeticiones. Dos con la misma son la
 * misma, aunque cambien el nombre, los días o los kilos (`routine_print` en la base, `CustomRoutines.print` en la app).
 */
export const routinePrint = (days: readonly Printable[]): string => days
  .map((day) => (day.exercises ?? []).map((e) => `${e.name.trim().toLowerCase()}:${e.series ?? ""}:${String(e.reps ?? "").trim()}`).join(","))
  .filter(Boolean).sort().join("|");

/** El nombre de la que ya tienes igual, o null. `except`: la que se está editando. */
export function twinRoutine(routines: readonly LibraryRoutine[], days: readonly Printable[], except?: string): LibraryRoutine | null {
  const print = routinePrint(days);
  return (print && routines.find((routine) => routine.id !== except && routinePrint(routine.sessions) === print)) || null;
}
export const twinMessage = (name: string) => `Ya tienes una igual: «${name}».`;
