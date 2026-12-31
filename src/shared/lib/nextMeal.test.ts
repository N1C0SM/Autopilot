import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { nextMeal } from "@/shared/lib/nextMeal";

const meals = ["Desayuno", "Media mañana", "Comida", "Merienda", "Cena"].map((name) => ({ name }));

describe("La comida que toca", () => {
  it("va por la hora y salta las ya hechas", () => {
    expect(nextMeal(meals, new Set(), 8)?.name).toBe("Desayuno");
    expect(nextMeal(meals, new Set(), 12)?.name).toBe("Media mañana");
    expect(nextMeal(meals, new Set(["Comida"]), 14)?.name).toBe("Merienda");
    expect(nextMeal(meals, new Set(), 22)?.name).toBe("Cena");
    expect(nextMeal(meals, new Set(["Cena"]), 22)).toBeNull();
    expect(nextMeal([{ name: "Toma 1" }, { name: "Toma 2" }], new Set(), 13)?.name).toBe("Toma 2");
  });
  it("las mismas horas en la app y los widgets", () => {
    expect(readFileSync("native/AutopilotWidgets/WorkoutActivityAttributes.swift", "utf8")).toContain('["desayuno": 11, "media manana": 13, "almuerzo": 16, "comida": 17, "merienda": 20, "cena": 24]');
  });
});
