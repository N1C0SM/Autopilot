import { useEffect, useSyncExternalStore } from "react";
import { ACHIEVEMENTS } from "@/shared/lib/habit";
import { fetchLibrary, type LibraryRoutine, saveLibrary } from "@/shared/lib/routineLibrary";
import { twinRoutine } from "@/shared/lib/routineShares";
import type { DayPlan } from "@/shared/types/training";
import { forgetGroups, knownGroups, loadGroups } from "@/shared/lib/friendGroups";
import { supabase } from "@/shared/integrations/supabase/client";

/** El chat de un grupo (`GroupChat` en la app; `20270101150000_group_chat.sql`): gratis, entre quienes están dentro. */
const rpc = supabase.rpc.bind(supabase) as unknown as (fn: string, args?: Record<string, unknown>) => PromiseLike<{ data: unknown; error: unknown }>;

export type GroupMessageKind = "text" | "workout" | "image" | "routine" | "medal";
export interface GroupMessage {
  id: string; user_id: string; name: string; kind: GroupMessageKind; body: string; at: string; is_me: boolean; cheers: number; cheered: boolean;
  /** Ancho entre alto de una imagen. */
  ratio?: number | null;
  /** Cuántas imágenes lleva: con varias, se deslizan. */
  pages?: number | null;
  /** La rutina que pasa: de quién es y lo justo para dibujarla. */
  routine?: { author: string; cover_url: string | null; days: DayPlan[] } | null;
  /** Solo en el móvil de quien lo escribe, hasta que llega. */
  state?: "sending" | "failed";
}
export interface GroupThread { messages: GroupMessage[]; more: boolean; muted: boolean }
export interface GroupChatInfo { group_id: string; name: string; photo_url: string | null; unread: number; last_name: string | null; last_kind: GroupMessageKind | null; last_body: string | null; last_at: string | null; muted: boolean }

export const CHAT_COPY = {
  tab: "Chat", info: "Grupo", placeholder: "Escribe al grupo", empty: "Aún no hay mensajes. Escribe el primero.", older: "Ver anteriores",
  cheer: "Animar", cheered: "Animado", copy: "Copiar", removeForAll: "Eliminar para todos", remove: "Borrar", retry: "No se ha enviado. Toca para reintentar.",
  limit: "Vas muy rápido. Espera un minuto.", failed: "No se pudo enviar. Inténtalo de nuevo.", gone: "Ya no estás en este grupo.",
  mute: "Silenciar avisos", unmute: "Activar avisos",
} as const;
/** Para contestar de un toque, sin teclado. */
export const QUICK_REPLIES = ["¿Quién entrena hoy?", "Voy para el gym", "Bien hecho", "Hoy descanso"] as const;

/** Lo que hace alguien y sale solo: su entreno o la medalla que acaba de ganar (con su nombre si enseña las suyas). */
export const workoutLine = (message: Pick<GroupMessage, "name" | "is_me" | "body"> & { kind?: GroupMessageKind }) => {
  const who = message.is_me ? "Has" : `${message.name} ha`;
  if (message.kind !== "medal") return `${who} entrenado${message.body ? ` ${message.body}` : ""}`;
  const medal = medalOf(message);
  return medal ? `${who} ganado «${medal.title}»` : `${who} ganado una medalla`;
};
export const medalOf = (message: Pick<GroupMessage, "body">) => ACHIEVEMENTS.find((a) => a.id === message.body);
/** «Mi PPL»: sus sesiones, como en Mis rutinas. */
export const chatRoutineLine = (days: readonly DayPlan[]) => `${days.length} ${days.length === 1 ? "sesión" : "sesiones"}${days.some((d) => d.day_title) ? ` · ${days.map((d) => d.day_title).filter(Boolean).join(", ")}` : ""}`;
/** «Ana: nos vemos a las 7», en la fila del grupo; vacío si nadie ha dicho nada. */
export const lastLine = (chat: GroupChatInfo | undefined) => !chat?.last_kind ? ""
  : chat.last_kind === "workout" || chat.last_kind === "medal" ? workoutLine({ kind: chat.last_kind, name: chat.last_name ?? "Alguien", is_me: chat.last_name === "Tú", body: chat.last_body ?? "" })
  : `${chat.last_name}: ${chat.last_kind === "routine" ? `rutina «${chat.last_body}»` : chat.last_body}`;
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
/** Una imagen en el chat (`20270101200000_group_sharing.sql`): la tarjeta de un entreno, de un escáner o de los músculos. Solo la ve el grupo. */
export const IMAGE_COPY = {
  button: "Enviar a un grupo", title: "Enviar a un grupo", note: "Sale en su chat y solo la ven quienes están dentro. Puedes borrarla cuando quieras.",
  send: "Enviar", sent: "Enviada", limit: "Hoy ya has enviado veinte imágenes. Mañana, más.", failed: "No se pudo enviar. Inténtalo de nuevo.",
} as const;
/** La reduce a JPEG (lado largo, 1440 px) antes de mandarla. */
async function chatJpeg(blob: Blob): Promise<{ data: string; ratio: number }> {
  const bitmap = await createImageBitmap(blob), scale = Math.min(1, 1440 / Math.max(bitmap.width, bitmap.height));
  const canvas = document.createElement("canvas");
  canvas.width = Math.round(bitmap.width * scale); canvas.height = Math.round(bitmap.height * scale);
  canvas.getContext("2d")?.drawImage(bitmap, 0, 0, canvas.width, canvas.height);
  return { data: canvas.toDataURL("image/jpeg", 0.85).split(",")[1] ?? "", ratio: bitmap.width / bitmap.height };
}
/** Varias en un solo mensaje, que se deslizan: las tarjetas de un entreno (`20270102060000_group_carousel.sql`). */
export async function sendImages(group: string, id: string, blobs: readonly Blob[]): Promise<"sent" | "limit" | "error"> {
  if (blobs.length === 1) return sendImage(group, id, blobs[0]);
  try {
    const made: { data: string; ratio: number }[] = [];
    for (const blob of blobs.slice(0, 12)) made.push(await chatJpeg(blob));
    const { data, error } = await rpc("send_group_images", { p_group: group, p_id: id, p_images: made.map((m) => m.data), p_ratio: made[0].ratio });
    return !error && (data === "sent" || data === "limit") ? data : "error";
  } catch { return "error"; }
}
export async function sendImage(group: string, id: string, blob: Blob): Promise<"sent" | "limit" | "error"> {
  try {
    const image = await chatJpeg(blob);
    const { data, error } = await rpc("send_group_image", { p_group: group, p_id: id, p_image: image.data, p_ratio: image.ratio });
    return !error && (data === "sent" || data === "limit") ? data : "error";
  } catch { return "error"; }
}
// Cada imagen se pide una vez; si falla, se puede volver a pedir.
const images = new Map<string, Promise<string | null>>();
export function loadImage(id: string, page = 0): Promise<string | null> {
  const key = `${id}#${page}`, known = images.get(key);
  if (known) return known;
  const next = Promise.resolve(rpc("group_image", page ? { p_id: id, p_page: page } : { p_id: id })).then(({ data, error }) => (!error && typeof data === "string" ? `data:image/jpeg;base64,${data}` : null)).catch(() => null)
    .then((url) => { if (!url) images.delete(key); return url; });
  images.set(key, next);
  return next;
}
/** Los mensajes que ya no están se olvidan del todo: tampoco queda su imagen guardada aquí. */
export const forgetMessages = (ids: readonly string[]) => [...images.keys()].filter((key) => ids.includes(key.split("#")[0])).forEach((key) => images.delete(key));
/** De lo anterior que ya se había cargado, lo que sigue en el chat: lo eliminado se quita también de tu pantalla. Sin respuesta, todo. */
export async function messagesLeft(ids: readonly string[]): Promise<Set<string>> {
  const { data, error } = await rpc("group_messages_left", { p_ids: ids });
  return new Set(error || !Array.isArray(data) ? ids : data as string[]);
}
/** El «+» del chat: lo que se puede mandar sin salir de él. */
export const ATTACH_COPY = {
  button: "Enviar algo", photo: "Foto", workout: "Mi último entreno", scan: "Mi último escáner", routine: "Una rutina",
  noWorkout: "Aún no tienes ningún entreno.", noScan: "Aún no tienes ningún escáner.", noRoutine: "Aún no tienes rutinas.", failed: "No se pudo preparar. Inténtalo de nuevo.",
} as const;
/** Una rutina del chat: de un toque queda en Mis rutinas, con sus mismos ejercicios. */
export const ROUTINE_COPY = { save: "Guardar en mis rutinas", saved: "Guardada", failed: "No se pudo guardar. Inténtalo de nuevo." } as const;
export const LIBRARY_CHANGED = "autopilot:library";
export async function saveChatRoutine(userId: string, id: string): Promise<{ name: string; twin: boolean } | null> {
  const client = supabase as unknown as Parameters<typeof fetchLibrary>[0];
  const [{ data, error }, library] = await Promise.all([rpc("save_group_routine", { p_id: id }), fetchLibrary(client, userId)]);
  const found = data as { name: string; days: DayPlan[]; cover_url: string | null } | null;
  if (error || !found || !library.available) return null;
  const twin = twinRoutine(library.routines, found.days);
  if (twin) return { name: twin.name, twin: true };
  const key = crypto.randomUUID();
  const routine: LibraryRoutine = { id: key, name: found.name, sessions: found.days.map((day) => ({ ...day, routine_id: key, routine_name: found.name, custom: true, ...(found.cover_url ? { cover_url: found.cover_url } : {}) })) };
  if (!(await saveLibrary(client, userId, [...library.routines, routine]))) return null;
  // «Compartida por Ana», en Mis rutinas.
  await rpc("keep_group_routine", { p_id: id, p_key: key });
  window.dispatchEvent(new Event(LIBRARY_CHANGED));
  return { name: found.name, twin: false };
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
