import { hasNutrition } from "./entitlements.ts";
import { entitledPlan } from "./scan-access.ts";

// deno-lint-ignore no-explicit-any
// eslint-disable-next-line @typescript-eslint/no-explicit-any
type AdminClient = { from: (table: string) => any; rpc: (fn: string, args?: Record<string, unknown>) => any };

/**
 * ¿Tiene ahora mismo plan de comidas? Para funciones que leen con la clave de servicio y se saltan
 * las políticas. Si la consulta falla, lanza: un fallo de red no debe borrar las comidas del calendario.
 */
export async function nutritionAllowed(admin: AdminClient, userId: string): Promise<boolean> {
  const [profile, campaign, isAdmin, isTrainer] = await Promise.all([
    admin.from("profiles").select("payment_status, subscription_tier, subscription_status, subscription_end, stripe_payment_id").eq("user_id", userId).maybeSingle(),
    admin.rpc("get_free_campaign"),
    admin.rpc("has_role", { _user_id: userId, _role: "admin" }),
    admin.rpc("has_role", { _user_id: userId, _role: "trainer" }),
  ]);
  const failed = profile.error || campaign.error || isAdmin.error || isTrainer.error;
  if (failed) throw failed;
  if (isAdmin.data || isTrainer.data || hasNutrition(profile.data, Date.now(), campaign.data === true)) return true;
  return (await entitledPlan(admin, userId)) !== null;
}
