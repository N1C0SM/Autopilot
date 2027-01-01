import { useEffect, useSyncExternalStore } from "react";
import { forgetGroups, knownGroups, loadGroups } from "@/shared/lib/friendGroups";
import { supabase } from "@/shared/integrations/supabase/client";

/** El chat de un grupo (`GroupChat` en la app; `20270101150000_group_chat.sql`): gratis, entre quienes están dentro. */
const rpc = supabase.rpc.bind(supabase) as unknown as (fn: string, args?: Record<string, unknown>) => PromiseLike<{ data: unknown; error: unknown }>;

export interface GroupMessage {
  id: string; user_id: string; name: string; kind: "text" | "workout"; body: string; at: string; is_me: boolean; cheers: number; cheered: boolean;
  /** Solo en el móvil de quien lo escribe, hasta que llega. */
  state?: "sending" | "failed";
}
export interface GroupThread { messages: GroupMessage[]; more: boolean; muted: boolean }
export interface GroupChatInfo { group_id: string; name: string; photo_url: string | null; unread: number; last_name: string | null; last_kind: "text" | "workout" | null; last_body: string | null; last_at: string | null; muted: boolean }

export const CHAT_COPY = {
  tab: "Chat", info: "Grupo", placeholder: "Escribe al grupo", empty: "Aún no hay mensajes. Escribe el primero.", older: "Ver anteriores",
  cheer: "Animar", cheered: "Animado", copy: "Copiar", remove: "Borrar", retry: "No se ha enviado. Toca para reintentar.",
  limit: "Vas muy rápido. Espera un minuto.", failed: "No se pudo enviar. Inténtalo de nuevo.", gone: "Ya no estás en este grupo.",
  mute: "Silenciar avisos", unmute: "Activar avisos",
} as const;
/** Para contestar de un toque, sin teclado. */
export const QUICK_REPLIES = ["¿Quién entrena hoy?", "Voy para el gym", "Bien hecho", "Hoy descanso"] as const;

export const workoutLine = (message: Pick<GroupMessage, "name" | "is_me" | "body">) =>
  `${message.is_me ? "Has" : `${message.name} ha`} entrenado${message.body ? ` ${message.body}` : ""}`;
/** «Ana: nos vemos a las 7», en la fila del grupo; vacío si nadie ha dicho nada. */
export const lastLine = (chat: GroupChatInfo | undefined) => !chat?.last_kind ? ""
  : chat.last_kind === "workout" ? workoutLine({ name: chat.last_name ?? "Alguien", is_me: chat.last_name === "Tú", body: chat.last_body ?? "" })
  : `${chat.last_name}: ${chat.last_body}`;
export const unreadLine = (chats: readonly GroupChatInfo[]) => {
  const waiting = chats.filter((c) => c.unread > 0), count = waiting.reduce((sum, c) => sum + c.unread, 0);
  return { count, groups: waiting.map((c) => c.group_id), text: count === 1 ? "1 mensaje nuevo" : `${count} mensajes nuevos` };
};
/** «Hoy», «Ayer» o «12 de enero», encima del primer mensaje de cada día. */
export function chatDay(iso: string, now = new Date()): string {
  const date = new Date(iso), start = (d: Date) => new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime();
  const days = Math.round((start(now) - start(date)) / 86_400_000);
  return days <= 0 ? "Hoy" : days === 1 ? "Ayer" : date.toLocaleDateString("es-ES", { day: "numeric", month: "long" });
}
export const chatTime = (iso: string) => new Date(iso).toLocaleTimeString("es-ES", { hour: "2-digit", minute: "2-digit" });

/** Lo nuevo manda; se conserva lo anterior que ya se había cargado y lo que aún está saliendo. */
export function mergeChat(old: readonly GroupMessage[], latest: readonly GroupMessage[]): GroupMessage[] {
  const known = new Set(latest.map((m) => m.id)), first = latest[0]?.at;
  const before = first ? old.filter((m) => !m.state && !known.has(m.id) && Date.parse(m.at) < Date.parse(first)) : [];
  return [...before, ...latest, ...old.filter((m) => m.state && !known.has(m.id))];
}

/** `undefined`: no se pudo leer. `null`: ya no estás dentro. */
export async function loadThread(group: string, before?: string): Promise<GroupThread | null | undefined> {
  const { data, error } = await rpc("group_chat", before ? { p_group: group, p_before: before } : { p_group: group });
  return error ? undefined : data as GroupThread | null;
}
export async function sendMessage(group: string, id: string, body: string): Promise<"sent" | "limit" | "missing" | "error"> {
  const { data, error } = await rpc("send_group_message", { p_group: group, p_id: id, p_body: body });
  return !error && (data === "sent" || data === "limit" || data === "missing") ? data : "error";
}
const yes = async (fn: string, args: Record<string, unknown>) => { const { data, error } = await rpc(fn, args); return !error && data === true; };
export const deleteMessage = (id: string) => yes("delete_group_message", { p_id: id });
export const cheerWorkout = (id: string, on: boolean) => yes("cheer_workout", { p_id: id, p_on: on });
export const muteGroup = (group: string, on: boolean) => yes("mute_group", { p_group: group, p_on: on });

// Cómo está cada chat: un solo sitio para el icono de arriba y la lista de grupos. `null`: el servidor aún no lo tiene.
let chats: GroupChatInfo[] | null = null;
const listeners = new Set<() => void>();
const publish = (next: GroupChatInfo[] | null) => { chats = next; listeners.forEach((tell) => tell()); };
export async function refreshGroupChats(): Promise<void> {
  const { data, error } = await rpc("my_group_chats");
  if (error || !Array.isArray(data)) return;
  const next = data as GroupChatInfo[], mine = knownGroups()?.filter((g) => g.joined).map((g) => g.id);
  publish(next);
  // La primera vez, y cuando entras o sales de uno desde otro sitio.
  if (!mine || mine.length !== next.length || next.some((c) => !mine.includes(c.group_id))) await loadGroups();
}
export const markChatRead = (group: string) => { if (chats?.some((c) => c.group_id === group && c.unread)) publish(chats.map((c) => (c.group_id === group ? { ...c, unread: 0 } : c))); };
export const useGroupChats = () => useSyncExternalStore((tell) => { listeners.add(tell); return () => { listeners.delete(tell); }; }, () => chats);
/** Lo mantiene al día con la app abierta: al entrar, al volver y cada minuto. */
export function useGroupChatSync(userId: string | undefined) {
  useEffect(() => {
    publish(null);
    forgetGroups();
    if (!userId) return;
    const load = () => { if (document.visibilityState === "visible") void refreshGroupChats(); };
    load();
    const timer = window.setInterval(load, 60_000);
    document.addEventListener("visibilitychange", load);
    return () => { window.clearInterval(timer); document.removeEventListener("visibilitychange", load); };
  }, [userId]);
}
