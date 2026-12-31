import type { Ranked } from "@/shared/lib/friendRanking";
import { rankOf } from "@/shared/lib/friendRanking";
import { supabase } from "@/shared/integrations/supabase/client";
import { toYmd } from "@/shared/lib/habit";

/** Grupos de amigos con su ranking (`FriendGroup` en la app; `20261231230000_friend_groups.sql`). Los tipos generados aún no conocen las funciones. */
const rpc = supabase.rpc.bind(supabase) as unknown as
  (fn: string, args?: Record<string, unknown>) => PromiseLike<{ data: unknown; error: unknown }>;

export interface GroupPerson extends Ranked { avatar_url: string | null }
export interface FriendGroup { id: string; name: string; mine: boolean; joined: boolean; from_name: string | null; size: number; people: GroupPerson[]; /** Invitados que aún no han dicho nada. */ waiting: string[] }

export const GROUP_COPY = {
  title: "Grupos", create: "Crear un grupo", hint: "Para picaros entre unos cuantos, cada grupo con su ranking.", name: "Nombre del grupo", placeholder: "Los del gym",
  edit: "Editar grupo", invite: "Invitar amigos", leave: "Salir del grupo", limit: "Ya estás en diez grupos. Sal de uno para crear otro.", failed: "No se pudo guardar. Inténtalo de nuevo.",
};
/** «Puesto 2 de 5». */
export const groupPlace = (group: FriendGroup) => {
  const me = group.people.find((p) => p.is_me);
  return group.people.length < 2 || !me ? "Solo estás tú, de momento" : `Puesto ${rankOf(group.people, me)} de ${group.people.length}`;
};
export const groupWaiting = (n: number) => (n === 1 ? "Falta 1 por aceptar." : `Faltan ${n} por aceptar.`);
export const groupInvite = (group: FriendGroup) => `${group.from_name ?? "Un amigo"} te invita. ${group.size === 1 ? "Hay 1 persona." : `Sois ${group.size + 1} contigo.`}`;

/** `null` si el servidor aún no tiene las funciones: no se enseña nada. */
export async function loadGroups(): Promise<FriendGroup[] | null> {
  const { data, error } = await rpc("my_friend_groups", { p_today: toYmd(new Date()) });
  return error || !Array.isArray(data) ? null : data as FriendGroup[];
}
const yes = async (fn: string, args: Record<string, unknown>) => { const { data, error } = await rpc(fn, args); return !error && data === true; };
export const answerGroup = (id: string, accept: boolean) => yes("answer_group_invite", { p_group: id, p_accept: accept });
export const leaveGroup = (id: string, user: string | null = null) => yes("leave_friend_group", { p_group: id, p_user: user });

/** Crea el grupo o guarda lo que ha cambiado. */
export async function saveGroup(group: FriendGroup | null, name: string, picked: string[]): Promise<"ok" | "limit" | "error"> {
  if (!group) {
    const { data, error } = await rpc("create_friend_group", { p_name: name, p_friends: picked });
    return error ? "error" : data ? "ok" : "limit";
  }
  const inside = [...group.people.filter((p) => !p.is_me).map((p) => p.user_id), ...group.waiting];
  const fresh = picked.filter((id) => !inside.includes(id)), gone = group.mine ? inside.filter((id) => !picked.includes(id)) : [];
  const jobs: Promise<boolean>[] = [];
  if (group.mine && name !== group.name) jobs.push(yes("rename_friend_group", { p_group: group.id, p_name: name }));
  if (fresh.length) jobs.push(yes("invite_to_group", { p_group: group.id, p_friends: fresh }));
  for (const id of gone) jobs.push(leaveGroup(group.id, id));
  return (await Promise.all(jobs)).every(Boolean) ? "ok" : "error";
}
