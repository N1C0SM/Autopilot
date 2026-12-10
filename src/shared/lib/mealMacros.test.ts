import { describe, expect, it } from "vitest";
import { mealIngredients, mealMacroDetail, mealMacroLabel, mealMacros, mealShare, splitExact, sumMacros } from "./mealMacros";

const target = { kcal: 2366, protein: 154, carbs: 280, fats: 70 };
const meals = ["Desayuno", "Almuerzo", "Merienda", "Cena"].map((name) => ({ name, description: name }));

describe("macros por comida", () => {
  it("las comidas suman exactamente el objetivo del día", () => {
    expect(sumMacros(mealMacros(meals, target))).toEqual(target);
  });

  it("respeta el reparto de la IA y sigue cuadrando aunque sus cifras no sumen bien", () => {
    const own = [
      { ...meals[0], protein: 30, carbs: 60, fats: 15 },
      { ...meals[1], protein: 50, carbs: 90, fats: 25 },
      { ...meals[2], protein: 20, carbs: 40, fats: 10 },
      { ...meals[3], protein: 45, carbs: 80, fats: 22 },
    ];
    const split = mealMacros(own, target);
    expect(sumMacros(split)).toEqual(target);
    expect(split[1].protein).toBeGreaterThan(split[2].protein);
  });

  it("sin gramos de la IA, reparte según el tipo de comida (no todas iguales)", () => {
    expect(mealMacros(meals, target).map((m) => m.protein)).toEqual([43, 51, 17, 43]);
    expect(mealShare("Media mañana")).toBeLessThan(mealShare("Almuerzo"));
  });

  it("lista los ingredientes con su peso y descarta los incompletos", () => {
    const meal = {
      name: "Almuerzo",
      description: "Pollo con arroz",
      ingredients: [{ food: "Arroz basmati, en crudo", grams: 80, unit: "g" }, { food: "Leche", grams: 200.4, unit: "ml" }, { food: "", grams: 10 }, { food: "Sal" }],
    };
    expect(mealIngredients(meal)).toEqual([
      { food: "Arroz basmati, en crudo", amount: "80 g" },
      { food: "Leche", amount: "200 ml" },
    ]);
    expect(mealIngredients(meals[0])).toEqual([]);
  });

  it("escribe la línea tranquila de cada comida y su lectura para VoiceOver", () => {
    const m = { kcal: 640, protein: 40, carbs: 62, fats: 14 };
    expect(mealMacroDetail(m)).toBe("P 40 g · H 62 g · G 14 g");
    expect(mealMacroLabel(m)).toBe("640 kcal: 40 g de proteína, 62 g de hidratos y 14 g de grasas");
    expect(mealMacroLabel({ ...m, kcal: 1234 })).toMatch(/^1\.234 kcal:/);
  });

  it("reparte enteros exactos", () => {
    expect(splitExact(10, [1, 1, 1])).toEqual([4, 3, 3]);
    expect(splitExact(7, [0, 0])).toEqual([4, 3]);
    expect(splitExact(5, [])).toEqual([]);
  });
});
