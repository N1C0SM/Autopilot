import { supabase } from "@/shared/integrations/supabase/client";

/** Funciones de `20261228170000_friends.sql` y `20261231210000_usernames.sql`; los tipos generados aún no las conocen. */
const rpc = supabase.rpc.bind(supabase) as unknown as
  (fn: string, args?: Record<string, unknown>) => PromiseLike<{ data: unknown; error: unknown }>;
const PENDING = "autopilot_friend_code";

export interface FriendRequest { user_id: string; username: string; name: string | null; avatar_url: string | null }

/** El código que lleva un enlace de invitar (o la invitación pegada entera); nunca se enseña. `null` si no es un enlace. */
export const linkCode = (text: string): string | null => text.match(/amigo\/([a-z0-9]{6,16})/i)?.[1].toUpperCase() ?? null;
/** «@Nico San» → «nicosan»: lo que puede llevar un nombre de usuario (`Friends.clean` en la app). */
export const cleanUsername = (text: string): string => text.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().replace(/[^a-z0-9_.]/g, "").slice(0, 20);
export const validUsername = (name: string) => /^[a-z0-9][a-z0-9_.]{1,18}[a-z0-9]$/.test(name);

/** El mismo texto que `Friends.invite` en la app. */
export const friendInvite = (code: string, username: string) => `Entrena conmigo en Autopilot: https://autopilotplan.com/amigo/${code}\nO búscame como @${username}.`;

/** Lo que se le dice a quien añade a alguien (`Friends.answers` en la app). */
export const ADD_ANSWERS = {
  sent: "Se lo hemos pedido. En cuanto acepte, entrenáis juntos.",
  added: "Ya entrenáis juntos.",
  friends: "Ya sois amigos.",
  self: "Ese eres tú.",
  missing: "No hay nadie con ese nombre.",
  limit: "Has llegado al límite. Prueba mañana.",
  error: "No se pudo enviar. Inténtalo de nuevo.",
} as const;
export type AddAnswer = keyof typeof ADD_ANSWERS;
export const NAME_ANSWERS = {
  taken: "Ese nombre ya está cogido.",
  invalid: "De 3 a 20 letras o números, sin espacios.",
  error: "No se pudo cambiar. Inténtalo de nuevo.",
} as const;

/** Un nombre de usuario se pide; un enlace pegado añade directamente, porque te lo ha dado su dueño. */
export async function addFriend(text: string): Promise<AddAnswer> {
  const code = linkCode(text);
  if (code) {
    const { data, error } = await rpc("add_friend", { p_code: code });
    return error ? "error" : data === true ? "added" : "missing";
  }
  const { data, error } = await rpc("request_friend", { p_username: cleanUsername(text) });
  return !error && typeof data === "string" && data in ADD_ANSWERS ? data as AddAnswer : "error";
}
export async function saveUsername(name: string): Promise<"ok" | keyof typeof NAME_ANSWERS> {
  if (!validUsername(name)) return "invalid";
  const { data, error } = await rpc("set_username", { p_username: name });
  return !error && (data === "ok" || data === "taken" || data === "invalid") ? data : "error";
}
export async function answerRequest(from: string, accept: boolean): Promise<boolean> {
  const { data, error } = await rpc("answer_friend_request", { p_from: from, p_accept: accept });
  return !error && data === true;
}

export const savePendingFriend = (code: string) => { try { localStorage.setItem(PENDING, code); } catch { /* sin espacio */ } };

/** La invitación que se aceptó antes de tener cuenta: se añade al entrar, una vez. Sin red, se reintenta la próxima. */
export async function claimPendingFriend(): Promise<boolean> {
  let code: string | null = null;
  try { code = localStorage.getItem(PENDING); } catch { /* bloqueado */ }
  if (!code) return false;
  const result = await addFriend(`amigo/${code}`);
  if (result !== "error") { try { localStorage.removeItem(PENDING); } catch { /* bloqueado */ } }
  return result === "added";
}
