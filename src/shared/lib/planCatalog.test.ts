import { describe, expect, it } from "vitest";
import { parseCatalog, perDayAnchor } from "@/shared/lib/planCatalog";

describe("plan catalog", () => {
  it("hides plans the admin turned off (only returned rows are shown)", () => {
    const plans = parseCatalog([{ key: "free", name: "Free", price: 0, features: [], not_included: [] }]);
    expect(plans.map((p) => p.key)).toEqual(["free"]);
  });
  it("uses the admin price and trial days", () => {
    const [plus] = parseCatalog([{ key: "training", name: "Plus", price: 35, trial_days: 14, features: ["A"], not_included: [] }]);
    expect(plus.price).toBe(35);
    expect(plus.trial_days).toBe(14);
  });
  it("blocks the button when new sign-ups are closed", () => {
    const [coach] = parseCatalog([{ key: "full", accepting_new_subscriptions: false }]);
    expect(coach.accepting).toBe(false);
  });
  it("drops 'not included' rows about human attention while Coach is hidden", () => {
    const rows = [{ key: "training", features: [], not_included: ["Atención personal", "Progresión automática"] }];
    expect(parseCatalog(rows)[0].notIncluded).toEqual(["Progresión automática"]);
    expect(parseCatalog([...rows, { key: "full", features: [] }])[0].notIncluded).toEqual(["Atención personal", "Progresión automática"]);
  });
});

describe("per-day price anchor", () => {
  it("never promises less than the real daily price", () => {
    expect(perDayAnchor(14.99)).toBe("menos de 0,50 € al día");
    expect(perDayAnchor(29)).toBe("menos de 0,97 € al día");
  });
  it("states the exact price when the month divides evenly", () => {
    expect(perDayAnchor(30)).toBe("1,00 € al día");
  });
  it("has nothing to anchor when the plan is free", () => {
    expect(perDayAnchor(0)).toBeNull();
  });
});
