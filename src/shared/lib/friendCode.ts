import { supabase } from "@/shared/integrations/supabase/client";

/** Las funciones llegan con `20261228170000_friends.sql`; los tipos generados aún no las conocen. */
const rpc = supabase.rpc.bind(supabase) as unknown as
  (fn: string, args?: Record<string, unknown>) => PromiseLike<{ data: unknown; error: unknown }>;
const PENDING = "autopilot_friend_code";

/** «#a7k2 m9…» → «A7K2M9…»; de un enlace o una invitación pegada entera, solo el código. */
export function cleanFriendCode(text: string): string {
  const found = text.match(/amigo\/([a-z0-9]+)/i)?.[1] ?? text.match(/#([a-z0-9]{6,})/i)?.[1] ?? text;
  return found.replace(/[^a-z0-9]/gi, "").toUpperCase().slice(0, 16);
}

export const friendLink = (code: string) => `https://autopilotplan.com/amigo/${code}`;
/** El mismo texto que `FriendCode.invite` en la app. */
export const friendInvite = (code: string) => `Entrena conmigo en Autopilot: ${friendLink(code)}\nO pon mi código #${code} en Ajustes.`;

export async function addFriend(code: string): Promise<"added" | "missing" | "error"> {
  const { data, error } = await rpc("add_friend", { p_code: cleanFriendCode(code) });
  return error ? "error" : data === true ? "added" : "missing";
}

export const savePendingFriend = (code: string) => { try { localStorage.setItem(PENDING, cleanFriendCode(code)); } catch { /* sin espacio */ } };

/** La invitación que se aceptó antes de tener cuenta: se añade al entrar, una vez. Sin red, se reintenta la próxima. */
export async function claimPendingFriend(): Promise<boolean> {
  let code: string | null = null;
  try { code = localStorage.getItem(PENDING); } catch { /* bloqueado */ }
  if (!code) return false;
  const result = await addFriend(code);
  if (result !== "error") { try { localStorage.removeItem(PENDING); } catch { /* bloqueado */ } }
  return result === "added";
}
