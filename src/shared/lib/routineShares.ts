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

/** A un grupo tuyo (`20270101200000_group_sharing.sql`): sale en su chat, con su autor, y cada uno la guarda si quiere. */
export async function shareRoutineWithGroup(client: Client, group: string, routine: LibraryRoutine): Promise<boolean> {
  const { data, error } = await client.rpc("share_routine_with_group", {
    _group: group, _name: routine.name, _days: routine.sessions, _cover: routine.sessions.find((session) => session.cover_url)?.cover_url ?? null, _source: routine.id || null,
  });
  return !error && Number(data) > 0;
}

/** Con quién tienes una rutina: `accepted`, es de los dos; si no, se la has pasado y aún no ha contestado. */
export type RoutineFriend = { routine_key: string; friend_id: string; friend_name: string; accepted: boolean; /** Te la pasó a ti. */ received?: boolean };
export async function fetchRoutineFriends(client: Client): Promise<RoutineFriend[]> {
  const { data, error } = await client.rpc("my_routine_friends");
  return error || !Array.isArray(data) ? [] : (data as RoutineFriend[]);
}
/** Te la pasaron: «Compartida por Ana». La pasaste tú: «Con Diego», «Con Diego y Marta». Vacío si es solo tuya (`RoutineFriend.line` en la app). */
export function withFriends(friends: readonly RoutineFriend[], key?: string | null): string {
  const both = friends.filter((friend) => friend.accepted && friend.routine_key === key), got = both.filter((friend) => friend.received);
  const names = (got.length ? got : both).map((friend) => friend.friend_name);
  return names.length === 0 ? "" : `${got.length ? "Compartida por" : "Con"} ${names.length === 1 ? names[0] : `${names.slice(0, -1).join(", ")} y ${names[names.length - 1]}`}`;
}

/** «Guardar»: desde ahora es de los dos; `key`, la clave con la que queda en tus rutinas. */
export async function acceptShared(client: Client, id: string, key: string) {
  const { error } = await client.rpc("accept_shared_routine", { _id: id, _key: key });
  if (error) await dismissShared(client, id);
}
/** Al borrar tu rutina deja de ser de los dos. */
export const leaveShared = (client: Client, key: string) => client.rpc("leave_shared_routine", { _key: key });
export const dismissShared = (client: Client, id: string) => client.rpc("dismiss_shared_routine", { _id: id });

/** El enlace que se manda a cualquiera (`20261231220000_routine_links.sql`; `RoutineLink` en la app). null si la base aún no lo tiene. */
export async function createRoutineLink(client: Client, routine: LibraryRoutine): Promise<string | null> {
  const { data, error } = await client.rpc("create_routine_link", {
    _name: routine.name, _days: routine.sessions, _cover: routine.sessions.find((session) => session.cover_url)?.cover_url ?? null,
  });
  return error || typeof data !== "string" ? null : data;
}
export const routineLinkText = (name: string, code: string) => `Te paso mi rutina «${name}» de Autopilot: https://autopilotplan.com/rutina/${code}`;

/** Lo que enseña la página del enlace: «missing» si ya no vale, null sin conexión. */
export type LinkedRoutine = { from_name: string | null; name: string; days: DayPlan[]; cover_url: string | null };
export async function fetchRoutineLink(client: Client, code: string): Promise<LinkedRoutine | "missing" | null> {
  const { data, error } = await client.rpc("get_routine_link", { _code: code });
  return error || !Array.isArray(data) ? null : (data[0] as LinkedRoutine | undefined) ?? "missing";
}

const PENDING = "autopilot_routine_code";
/** El enlace abierto: espera aquí hasta entrar con tu cuenta. */
export const savePendingRoutine = (code: string) => { try { localStorage.setItem(PENDING, code); } catch { /* sin espacio */ } };
export const ROUTINE_LINK_ANSWERS = { mine: "Esta rutina es tuya.", have: "Ya la tienes en Mis rutinas.", missing: "Este enlace ya no vale." } as const;
/** La recoge al entrar: «added» la deja esperando en Entreno. Sin red, se reintenta la próxima vez. */
export async function claimPendingRoutine(client: Client): Promise<"added" | keyof typeof ROUTINE_LINK_ANSWERS | null> {
  let code: string | null = null;
  try { code = localStorage.getItem(PENDING); } catch { /* bloqueado */ }
  if (!code) return null;
  const { data, error } = await client.rpc("claim_routine_link", { _code: code });
  if (error) return null;
  try { localStorage.removeItem(PENDING); } catch { /* bloqueado */ }
  return data === "added" || data === "mine" || data === "have" || data === "missing" ? data : null;
}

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
