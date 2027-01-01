import { supabase } from "@/shared/integrations/supabase/client";
import type { ReportReason } from "@/shared/lib/feedback";

/** Bloquear y denunciar (`Safety` en la app; `20261231237000_social_plus.sql`). */
const rpc = supabase.rpc.bind(supabase) as unknown as (fn: string, args?: Record<string, unknown>) => PromiseLike<{ data: unknown; error: unknown }>;
const yes = async (fn: string, args: Record<string, unknown>) => { const { data, error } = await rpc(fn, args); return !error && data === true; };

export const SAFETY_COPY = {
  report: "Denunciar", reportGroup: "Denunciar grupo", block: "Bloquear",
  blockAsk: (name: string) => `¿Bloquear a ${name}? Dejáis de ser amigos, no os veis en los grupos y no puede volver a pedírtelo. No se lo decimos.`,
  blocked: (name: string) => `Has bloqueado a ${name}.`,
  also: "Bloquear también", alsoHint: "Dejáis de ser amigos y no os veis en los grupos.",
  ask: "¿Qué pasa?", placeholder: "Cuéntanos más, si quieres", detail: "Lo revisamos nosotros. La otra persona no se entera.",
  sent: "Gracias. Lo revisamos cuanto antes.", failed: "No se pudo enviar. Inténtalo de nuevo.",
  list: "Personas bloqueadas", unblock: "Desbloquear",
} as const;

export interface Blocked { user_id: string; name: string }
export const blockUser = (id: string, on = true) => yes("block_user", { p_user: id, p_on: on });
/** Vacío también si el servidor aún no tiene la función. */
export async function loadBlocks(): Promise<Blocked[]> {
  const { data, error } = await rpc("my_blocks");
  return error || !Array.isArray(data) ? [] : data as Blocked[];
}
export const reportAbuse = (reason: ReportReason, message: string, target: { user?: string; group?: string; chat?: string }) =>
  yes("report_abuse", { p_reason: reason, p_message: message.trim(), p_user: target.user ?? null, p_group: target.group ?? null, ...(target.chat && { p_chat: target.chat }) });
