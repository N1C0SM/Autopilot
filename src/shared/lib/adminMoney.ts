import { supabase } from "@/shared/integrations/supabase/client";
import { getConsumerPlan } from "@/shared/lib/entitlements";
import type { MetricsProfile } from "@/shared/lib/adminMetrics";

/** Lo que te queda cada mes (Admin → Dinero). Misma cuenta que `MoneyPlan` en la app: cambia las dos a la vez. */
export interface MoneyCost { id: string; name: string; amount: number; every: "month" | "year" }
export interface MoneyGoal { id: string; name: string; users: number }
export interface MoneyPlan { plus: number; coach: number; vat: number; fee: number; costs: MoneyCost[]; goals: MoneyGoal[] }
export interface Payers { plus: number; coach: number }

export const DEFAULT_MONEY: MoneyPlan = {
  plus: 14.99, coach: 49, vat: 21, fee: 15,
  costs: [
    { id: "lovable", name: "Lovable", amount: 20, every: "month" },
    { id: "apple", name: "Apple Developer", amount: 100, every: "year" },
  ],
  goals: [
    { id: "cubrir", name: "Cubrir los gastos", users: 3 },
    { id: "validar", name: "Validar que la gente paga", users: 10 },
    { id: "crecer", name: "Empezar a ganar dinero", users: 50 },
    { id: "cien", name: "Los primeros 100", users: 100 },
  ],
};

const amount = (value: unknown, fallback: number) => (typeof value === "number" && Number.isFinite(value) && value >= 0 ? value : fallback);

export function readMoneyPlan(raw: unknown): MoneyPlan {
  const data = (raw && typeof raw === "object" ? raw : {}) as Partial<MoneyPlan>;
  return {
    plus: amount(data.plus, DEFAULT_MONEY.plus), coach: amount(data.coach, DEFAULT_MONEY.coach),
    vat: amount(data.vat, DEFAULT_MONEY.vat), fee: amount(data.fee, DEFAULT_MONEY.fee),
    costs: Array.isArray(data.costs)
      ? data.costs.map((cost, i) => ({ id: String(cost?.id ?? i), name: String(cost?.name ?? ""), amount: amount(cost?.amount, 0), every: cost?.every === "year" ? "year" : "month" }))
      : DEFAULT_MONEY.costs,
    goals: Array.isArray(data.goals)
      ? data.goals.map((goal, i) => ({ id: String(goal?.id ?? i), name: String(goal?.name ?? ""), users: Math.round(amount(goal?.users, 0)) }))
      : DEFAULT_MONEY.goals,
  };
}

/** Precio × usuarios − IVA − comisión de Apple (sobre el precio sin IVA) − tus gastos al mes. */
export function monthlyMoney(plan: MoneyPlan, payers: Payers) {
  const gross = plan.plus * payers.plus + plan.coach * payers.coach;
  const base = gross / (1 + plan.vat / 100);
  const apple = (base * plan.fee) / 100;
  const costs = plan.costs.reduce((sum, cost) => sum + (cost.every === "year" ? cost.amount / 12 : cost.amount), 0);
  return { gross, vat: gross - base, apple, costs, net: base - apple - costs };
}

/** Lo que deja cada usuario de Plus al mes, ya sin IVA ni comisión. */
export const perUser = (plan: MoneyPlan) => (plan.plus / (1 + plan.vat / 100)) * (1 - plan.fee / 100);

/** Con cuántos usuarios de Plus se cubren los gastos; `null` si no se puede (precio o comisión que no dejan nada). */
export function breakEven(plan: MoneyPlan): number | null {
  const each = perUser(plan), costs = monthlyMoney(plan, { plus: 0, coach: 0 }).costs;
  return costs <= 0 ? 0 : each > 0 ? Math.ceil(costs / each - 1e-9) : null;
}
export const MONEY_STEPS = [1, 2, 3, 5, 10, 25, 50, 100];

/** Quien paga de verdad: los días de prueba aún no dejan dinero. */
export function payingClients(profiles: MetricsProfile[]): Payers {
  const paying = profiles.filter((p) => p.subscription_status !== "trialing").map((p) => getConsumerPlan(p));
  return { plus: paying.filter((p) => p === "plus").length, coach: paying.filter((p) => p === "coach").length };
}

const LOCAL = "admin-money";
// La tabla no está en los tipos generados hasta que exista en la base.
const table = () => (supabase as unknown as { from: (name: string) => ReturnType<typeof supabase.from> }).from("admin_money");

export async function loadMoneyPlan(): Promise<MoneyPlan> {
  const { data } = await table().select("config").limit(1).maybeSingle();
  const remote = (data as { config?: unknown } | null)?.config;
  if (remote) return readMoneyPlan(remote);
  try { return readMoneyPlan(JSON.parse(localStorage.getItem(LOCAL) ?? "null")); } catch { return DEFAULT_MONEY; }
}

/** `false`: solo ha quedado en este dispositivo. */
export async function saveMoneyPlan(plan: MoneyPlan): Promise<boolean> {
  try { localStorage.setItem(LOCAL, JSON.stringify(plan)); } catch { /* sin almacenamiento */ }
  const { error } = await table().upsert({ id: true, config: plan, updated_at: new Date().toISOString() } as never);
  return !error;
}
