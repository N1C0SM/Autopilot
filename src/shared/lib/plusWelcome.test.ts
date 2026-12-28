import { beforeEach, describe, expect, it } from "vitest";
import { expectPlusWelcome, plusJustUnlocked, takeFirstTour } from "./plusWelcome";

describe("bienvenida a Plus y recorrido", () => {
  beforeEach(() => localStorage.clear());

  it("celebra solo al pasar de gratis a Plus, una vez", () => {
    expect(plusJustUnlocked("a", true)).toBe(false); // ya lo tenía
    expect(plusJustUnlocked("b", false)).toBe(false);
    expect(plusJustUnlocked("b", true)).toBe(true);
    expect(plusJustUnlocked("b", true)).toBe(false);
    expectPlusWelcome("c");
    expect(plusJustUnlocked("c", true)).toBe(true);
  });

  it("enseña la app una vez y solo a cuentas nuevas", () => {
    const now = Date.parse("2026-12-28T12:00:00Z");
    expect(takeFirstTour("a", "2026-12-01T12:00:00Z", now)).toBe(false);
    expect(takeFirstTour("b", "2026-12-28T11:00:00Z", now)).toBe(true);
    expect(takeFirstTour("b", "2026-12-28T11:00:00Z", now)).toBe(false);
  });
});
