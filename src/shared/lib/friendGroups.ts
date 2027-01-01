import type { Ranked } from "@/shared/lib/friendRanking";
import { ADD_ANSWERS, type AddAnswer } from "@/shared/lib/friendInvites";
import { rankOf } from "@/shared/lib/friendRanking";
import { supabase } from "@/shared/integrations/supabase/client";
import { toYmd } from "@/shared/lib/habit";

/** Grupos de amigos con su ranking (`FriendGroup` en la app; `20261231234000_group_admins.sql`). Los tipos generados aún no conocen las funciones. */
const rpc = supabase.rpc.bind(supabase) as unknown as
  (fn: string, args?: Record<string, unknown>) => PromiseLike<{ data: unknown; error: unknown }>;

export interface GroupPerson extends Ranked { avatar_url: string | null; is_admin?: boolean; /** Quien lo creó: nadie lo saca. */ is_creator?: boolean }
export interface GroupGuest { user_id: string; name: string; avatar_url: string | null }
export interface FriendGroup { id: string; name: string; description?: string; photo_url?: string | null; /** Lo administras. */ mine: boolean; joined: boolean; from_name: string | null; size: number; people: GroupPerson[]; /** Invitados que aún no han dicho nada. */ waiting: string[]; pending?: GroupGuest[] }

export const GROUP_COPY = {
  title: "Grupos", create: "Crear un grupo", hint: "Para hablar, animaros y pasaros rutinas entre unos cuantos.", sees: "Dentro hay un chat, y veis cuándo entrenáis, qué sesión y el nivel de cada músculo. El ranking cuenta días, músculos y medallas. Nunca los kilos.", name: "Nombre del grupo", placeholder: "Los del gym",
  edit: "Editar grupo", invite: "Añadir personas", description: "Descripción", descriptionHint: "De qué va el grupo (si quieres)", photo: "Poner foto", change: "Cambiar foto", noPhoto: "Quitar la foto",
  admin: "Administrador", compare: "Comparar músculos", add: "Añadir a amigos", asked: "Solicitud enviada", makeAdmin: "Hacer administrador", dropAdmin: "Quitar como administrador", remove: "Sacar del grupo", everyone: "Tus amigos ya están en el grupo.", leave: "Salir del grupo", limit: "Ya estás en diez grupos. Sal de uno para crear otro.", failed: "No se pudo guardar. Inténtalo de nuevo.",
};
/** «Puesto 2 de 5»; sin Plus no se sabe el puesto: cuántos sois. */
export const groupPlace = (group: FriendGroup, plus = true) => {
  const me = group.people.find((p) => p.is_me);
  if (!plus && group.people.length > 1) return `${group.people.length} personas`;
  return group.people.length < 2 || !me ? "Solo estás tú, de momento" : `Puesto ${rankOf(group.people, me)} de ${group.people.length}`;
};
export const groupInvite = (group: FriendGroup) => `${group.from_name ?? "Un amigo"} te invita. ${group.size === 1 ? "Hay 1 persona." : `Sois ${group.size + 1} contigo.`}`;

/** `null` si el servidor aún no tiene las funciones: no se enseña nada. */
export async function loadGroups(): Promise<FriendGroup[] | null> {
  const { data, error } = await rpc("my_friend_groups", { p_today: toYmd(new Date()) });
  if (error || !Array.isArray(data)) return null;
  known = data as FriendGroup[];
  return known;
}
// Los últimos leídos: el chat se abre al tocar, sin esperar a la red.
let known: FriendGroup[] | null = null;
export const knownGroups = () => known;
export const forgetGroups = () => { known = null; };
/** Con un solo grupo (o uno solo que leer) y ninguna invitación, el icono de arriba abre su chat; si no, Amigos (`GroupChats.direct` en la app). */
export function directGroup(groups: readonly FriendGroup[] | null, unread: readonly string[]): FriendGroup | null {
  if (!groups || groups.some((g) => !g.joined)) return null;
  if (groups.length === 1) return groups[0];
  return unread.length === 1 ? groups.find((g) => g.id === unread[0]) ?? null : null;
}
const yes = async (fn: string, args: Record<string, unknown>) => { const { data, error } = await rpc(fn, args); return !error && data === true; };
export const answerGroup = (id: string, accept: boolean) => yes("answer_group_invite", { p_group: id, p_accept: accept });
export const leaveGroup = (id: string, user: string | null = null) => yes("leave_friend_group", { p_group: id, p_user: user });

/** Un administrador nombra o quita a otro. */
export const setAdmin = (id: string, user: string, admin: boolean) => yes("set_group_admin", { p_group: id, p_user: user, p_admin: admin });
/** Pedirle amistad a alguien del grupo, sin saber su usuario. */
export async function askGroupFriend(id: string, user: string): Promise<AddAnswer> {
  const { data, error } = await rpc("request_group_friend", { p_group: id, p_user: user });
  return !error && typeof data === "string" && data in ADD_ANSWERS ? data as AddAnswer : "error";
}
export const inviteToGroup = (id: string, friends: string[]) => yes("invite_to_group", { p_group: id, p_friends: friends });

export interface GroupDraft { name: string; description: string; photo: string | null }
/** Crea el grupo (con su gente) o guarda su nombre, descripción y foto. */
export async function saveGroup(group: FriendGroup | null, draft: GroupDraft, picked: string[]): Promise<"ok" | "limit" | "error"> {
  if (!group) {
    const { data, error } = await rpc("create_friend_group", { p_name: draft.name, p_friends: picked, p_description: draft.description, p_photo: draft.photo });
    return error ? "error" : data ? "ok" : "limit";
  }
  // Solo viaja la foto si ha cambiado; vacía, se quita.
  const photo = draft.photo === (group.photo_url ?? null) ? null : draft.photo ?? "";
  return await yes("update_friend_group", { p_group: group.id, p_name: draft.name, p_description: draft.description, p_photo: photo }) ? "ok" : "error";
}

let next: string | null = null;
/** A quién abrir al llegar a Amigos desde el grupo. */
export const openFriendNext = (id: string | null) => { next = id; };
export const friendToOpen = () => next;
