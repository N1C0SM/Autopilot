import { supabase } from "@/shared/integrations/supabase/client";

/** Sugerencias de la gente (`Feedback` en la app): mismos textos en los dos lados. */
export type FeedbackKind = "idea" | "bug" | "other" | "cancel" | "report";
export const FEEDBACK_KINDS: readonly { id: Exclude<FeedbackKind, "cancel" | "report">; title: string }[] = [
  { id: "idea", title: "Una idea" }, { id: "bug", title: "Algo falla" }, { id: "other", title: "Otra cosa" },
];
export const CANCEL_REASONS: readonly { id: string; title: string }[] = [
  { id: "price", title: "Es caro" }, { id: "use", title: "No lo uso bastante" }, { id: "missing", title: "Le falta algo" },
  { id: "bug", title: "Algo no va bien" }, { id: "other", title: "Otro motivo" },
];
/** Por qué se denuncia a alguien o a un grupo (`Safety.reasons` en la app). */
export type ReportReason = "offensive" | "harass" | "fake" | "other";
export const REPORT_REASONS: readonly { id: ReportReason; title: string }[] = [
  { id: "offensive", title: "Es ofensivo" }, { id: "harass", title: "Me molesta" }, { id: "fake", title: "Se hace pasar por otro" }, { id: "other", title: "Otra cosa" },
];
export const FEEDBACK_COPY = {
  title: "¿Qué te gustaría que tuviera Autopilot?",
  detail: "Una idea, algo que falla o lo que cambiarías. Lo leemos todo.",
  placeholder: "Escríbelo con tus palabras",
  thanks: "¡Gracias! Lo leemos y lo tenemos en cuenta.",
  failed: "No se pudo enviar. Inténtalo de nuevo.",
};
export const CANCEL_COPY = {
  title: "Vaya, ¿te vas?",
  detail: "Mantienes el acceso hasta el final del periodo que ya has pagado y no se te volverá a cobrar. Tu rutina y tus registros se quedan.",
  ask: "¿Nos dices por qué? Es opcional.",
  placeholder: "¿Qué podríamos mejorar?",
  stay: "Quedarme con Plus",
  leave: "Cancelar suscripción",
  bye: "Hecho. ¡Que te vaya muy bien!",
};

export interface FeedbackRow { id: string; user_id: string; kind: FeedbackKind; reason: string | null; message: string; read_at: string | null; created_at: string; /** El mensaje de chat denunciado, mientras exista. */ chat_message?: string | null }
export const feedbackLabel = (row: Pick<FeedbackRow, "kind" | "reason">) => row.kind === "report"
  ? `Denuncia: ${REPORT_REASONS.find((r) => r.id === row.reason)?.title.toLowerCase() ?? "otra cosa"}`
  : row.kind === "cancel"
  ? `Cancela${row.reason ? `: ${CANCEL_REASONS.find((r) => r.id === row.reason)?.title.toLowerCase() ?? ""}` : ""}`
  : FEEDBACK_KINDS.find((k) => k.id === row.kind)?.title ?? "Otra cosa";

/** Por qué se va la gente, de más a menos. */
export function cancelReasons(rows: readonly FeedbackRow[]): { title: string; count: number }[] {
  return CANCEL_REASONS.map(({ id, title }) => ({ title, count: rows.filter((r) => r.kind === "cancel" && r.reason === id).length }))
    .filter((r) => r.count > 0).sort((a, b) => b.count - a.count);
}

type Loose = { rpc: (name: string, args: object) => PromiseLike<{ data: unknown; error: unknown }>; from: (name: string) => ReturnType<typeof supabase.from> };
const db = supabase as unknown as Loose;
export async function sendFeedback(kind: FeedbackKind, message: string, reason: string | null = null): Promise<boolean> {
  if (!reason && !message.trim()) return false;
  const { data, error } = await db.rpc("send_feedback", { _kind: kind, _reason: reason, _message: message.trim() });
  return !error && data === true;
}
/** `null`: no se pudo leer. */
export async function loadFeedback(): Promise<FeedbackRow[] | null> {
  const { data, error } = await db.from("user_feedback").select("*").order("created_at", { ascending: false }).limit(200);
  return error ? null : (data as unknown as FeedbackRow[]);
}
export async function markFeedbackRead(ids: string[]): Promise<void> {
  if (ids.length) await db.from("user_feedback").update({ read_at: new Date().toISOString() } as never).in("id", ids);
}
