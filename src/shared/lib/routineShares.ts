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
  const args = {
    _friend: friend, _name: routine.name, _days: routine.sessions,
    _cover: routine.sessions.find((session) => session.cover_url)?.cover_url ?? null,
  };
  const { error } = await client.rpc("share_routine", { ...args, _source: routine.id || null });
  // La base que aún no sabe de quién es cada una (sin `_source`) también vale para enviarla.
  return !error || !(await client.rpc("share_routine", args)).error;
}

/** Con quién tienes una rutina: `accepted`, es de los dos; si no, se la has pasado y aún no ha contestado. */
export type RoutineFriend = { routine_key: string; friend_id: string; friend_name: string; accepted: boolean };
export async function fetchRoutineFriends(client: Client): Promise<RoutineFriend[]> {
  const { data, error } = await client.rpc("my_routine_friends");
  return error || !Array.isArray(data) ? [] : (data as RoutineFriend[]);
}
/** «Con Diego», «Con Diego y Marta»; vacío si es solo tuya (`RoutineFriend.line` en la app). */
export function withFriends(friends: readonly RoutineFriend[], key?: string | null): string {
  const names = friends.filter((friend) => friend.accepted && friend.routine_key === key).map((friend) => friend.friend_name);
  return names.length === 0 ? "" : `Con ${names.length === 1 ? names[0] : `${names.slice(0, -1).join(", ")} y ${names[names.length - 1]}`}`;
}

/** «Guardar»: desde ahora es de los dos; `key`, la clave con la que queda en tus rutinas. */
export async function acceptShared(client: Client, id: string, key: string) {
  const { error } = await client.rpc("accept_shared_routine", { _id: id, _key: key });
  if (error) await dismissShared(client, id);
}
/** Al borrar tu rutina deja de ser de los dos. */
export const leaveShared = (client: Client, key: string) => client.rpc("leave_shared_routine", { _key: key });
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
