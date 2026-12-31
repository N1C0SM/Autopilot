import { supabase } from "@/shared/integrations/supabase/client";
import { getConsumerPlan } from "@/shared/lib/entitlements";
import type { MetricsProfile } from "@/shared/lib/adminMetrics";

/** Lo que te queda cada mes (Admin → Dinero). Misma cuenta que `MoneyPlan` en la app: cambia las dos a la vez. */
export interface MoneyCost { id: string; name: string; amount: number; every: "month" | "year" }
export interface MoneyPlan { plus: number; coach: number; vat: number; fee: number; costs: MoneyCost[] }
export interface Payers { plus: number; coach: number }

export const DEFAULT_MONEY: MoneyPlan = {
  plus: 14.99, coach: 49, vat: 21, fee: 15,
  costs: [{ id: "apple", name: "Cuota de desarrollador de Apple", amount: 99, every: "year" }],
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
