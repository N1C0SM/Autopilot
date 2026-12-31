import { describe, expect, it } from "vitest";
import { breakEven, DEFAULT_MONEY, monthlyMoney, payingClients, perUser, readMoneyPlan } from "@/shared/lib/adminMoney";

describe("dinero del admin", () => {
  it("resta IVA, Apple y gastos", () => {
    const m = monthlyMoney(DEFAULT_MONEY, { plus: 100, coach: 0 });
    expect(m.gross).toBeCloseTo(1499);
    expect(m.vat).toBeCloseTo(260.16, 2);
    expect(m.apple).toBeCloseTo(185.83, 2);
    expect(m.costs).toBeCloseTo(28.33, 2);
    expect(m.net).toBeCloseTo(1024.68, 2);
  });
  it("sin nadie de pago, solo quedan los gastos", () => expect(monthlyMoney(DEFAULT_MONEY, { plus: 0, coach: 0 }).net).toBeCloseTo(-28.33, 2));
  it("dice cuánto deja cada uno y con cuántos se cubren los gastos", () => {
    expect(perUser(DEFAULT_MONEY)).toBeCloseTo(10.53, 2);
    expect(breakEven(DEFAULT_MONEY)).toBe(3);
    expect(breakEven({ ...DEFAULT_MONEY, vat: 0 })).toBe(3);
    expect(breakEven({ ...DEFAULT_MONEY, costs: [] })).toBe(0);
    expect(breakEven({ ...DEFAULT_MONEY, plus: 0 })).toBeNull();
  });
  it("quien está de prueba no cuenta", () => {
    const base = { user_id: "a", payment_status: "paid", subscription_tier: "training", subscription_end: null, stripe_payment_id: null };
    expect(payingClients([{ ...base, subscription_status: "active" }, { ...base, subscription_status: "trialing" }] as never)).toEqual({ plus: 1, coach: 0 });
  });
  it("lee lo guardado aunque falte algo", () => {
    expect(readMoneyPlan(null)).toEqual(DEFAULT_MONEY);
    expect(readMoneyPlan({ fee: 30, costs: [] })).toEqual({ ...DEFAULT_MONEY, fee: 30, costs: [] });
  });
});
