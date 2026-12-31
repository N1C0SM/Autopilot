import { supabase } from "@/shared/integrations/supabase/client";
import type { Database } from "@/shared/integrations/supabase/types";

type Cancellation = Database["public"]["Tables"]["admin_notifications"]["Row"];
type AccountNotice = Database["public"]["Tables"]["notifications"]["Row"];

/** Un aviso del panel, venga de donde venga, con el sitio donde se resuelve. Igual que `AdminNotice` en la app. */
export interface AdminNotice {
  id: string;
  from: "cuenta" | "suscripcion";
  title: string;
  detail: string;
  at: string;
  read: boolean;
  target: "routines" | "roadmap" | "users" | "feedback" | null;
  /** De quién es, si se abre su ficha. */
  userId?: string;
}

const TARGETS: Record<string, AdminNotice["target"]> = { routine_pending: "routines", launch_ready: "roadmap", feedback: "feedback" };
/** La tabla aún no existe en esa base: no es un fallo, es que no hay avisos de ese tipo. */
const MISSING = ["42P01", "PGRST205"];

export function cancellationNotice(row: Cancellation, name: string | undefined): AdminNotice {
  const who = name || "Una cuenta eliminada";
  const plan = row.plan_key === "coach" ? "Coach" : "Plus";
  const until = row.period_end ? new Date(row.period_end).toLocaleDateString("es-ES", { day: "numeric", month: "long" }) : null;
  const scheduled = row.kind === "scheduled_cancel";
  return {
    id: row.id, from: "suscripcion", at: row.created_at, read: Boolean(row.read_at),
    title: scheduled ? `${who} cancela ${plan}` : `${who} ya no tiene ${plan}`,
    detail: scheduled ? (until ? `Lo conserva hasta el ${until}.` : "Lo conserva hasta que acabe el periodo pagado.") : "Su suscripción ha terminado.",
    target: "users", userId: row.user_id,
  };
}

/** Los avisos de tu cuenta (rutinas por revisar, lanzamiento) y las cancelaciones de Stripe, juntos y por fecha. */
export async function loadAdminNotices(adminId: string, names: Map<string, string>): Promise<AdminNotice[]> {
  const [account, cancellations] = await Promise.all([
    supabase.from("notifications").select("*").eq("user_id", adminId).in("type", Object.keys(TARGETS)).order("created_at", { ascending: false }).limit(50),
    supabase.from("admin_notifications").select("*").order("created_at", { ascending: false }).limit(50),
  ]);
  const failed = [account.error, cancellations.error].find((error) => error && !MISSING.includes(error.code));
  if (failed) throw failed;
  return [
    ...(account.data ?? []).map((row: AccountNotice): AdminNotice => ({
      id: row.id, from: "cuenta", title: row.title, detail: row.message, at: row.created_at, read: row.read, target: TARGETS[row.type] ?? null,
    })),
    ...(cancellations.data ?? []).map((row) => cancellationNotice(row, names.get(row.user_id))),
  ].sort((a, b) => b.at.localeCompare(a.at));
}

export async function markAdminNoticesRead(notices: AdminNotice[]): Promise<boolean> {
  const ids = (from: AdminNotice["from"]) => notices.filter((n) => !n.read && n.from === from).map((n) => n.id);
  const account = ids("cuenta"), cancellations = ids("suscripcion");
  const results = await Promise.all([
    account.length ? supabase.from("notifications").update({ read: true }).in("id", account) : { error: null },
    cancellations.length ? supabase.from("admin_notifications").update({ read_at: new Date().toISOString() }).in("id", cancellations) : { error: null },
  ]);
  return results.every((r) => !r.error);
}
