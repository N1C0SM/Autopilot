import { describe, expect, it } from "vitest";
import { firstCharge, plusPerks, rivals } from "@/shared/lib/plusPerks";

describe("plusPerks", () => {
  it("habla de ti cuando hay datos", () => {
    const text = plusPerks({ kcal: 2457, score: 7.2, last: { name: "Prensa", weight: "80", reps: 6 }, friends: ["Nico Pérez", "Ana"] }).map((perk) => perk.detail);
    expect(text).toEqual([
      "Tus 2.457 kcal, en comidas con lo que te gusta",
      "Tu 7,2, músculo a músculo, y qué hacer para subirlo",
      "Última vez, Prensa: 80 kg × 6. Te digo cuánto toca hoy",
      "Tú contra Nico y Ana: quién entrena más y quién gana en cada músculo",
    ]);
  });
  it("sin datos, lo general; nunca un hueco", () => {
    for (const perk of plusPerks()) expect(perk.detail).not.toMatch(/undefined|null|NaN/);
    expect(rivals(["A", "B", "C"])).toBe("Tú contra tus 3 amigos");
  });
  it("primer cobro: siete días después, también al cambiar de mes", () => {
    expect(firstCharge(new Date(2027, 0, 1))).toBe("8 de enero");
    expect(firstCharge(new Date(2027, 0, 28))).toBe("4 de febrero");
  });
});
