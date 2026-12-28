import { describe, expect, it } from "vitest";
import { addToList, FOOD_LIKES, readAllergies, readLikes, writeLikes } from "@/shared/lib/foodPrefs";

describe("gustos de comida", () => {
  it("convierte lo escrito en chips, sin repetir ni distinguir acentos", () => {
    expect(addToList(["Pollo"], "arroz, pollo; salmón a la plancha", FOOD_LIKES)).toEqual(["Pollo", "Arroz", "Salmón a la plancha"]);
    expect(addToList([], "atun", FOOD_LIKES)).toEqual(["Atún"]);
    expect(addToList(["Atún"], "  , ", FOOD_LIKES)).toEqual(["Atún"]);
  });
  it("lee lo guardado y conserva comidas al día y cocina al escribir", () => {
    const prefs = "3 comidas al día · Cocina: Algo de cocina · Evitar: setas · Le gusta: Pollo, Arroz";
    expect(readLikes(prefs)).toEqual(["Pollo", "Arroz"]);
    expect(writeLikes(prefs, ["Pasta"])).toBe("3 comidas al día · Cocina: Algo de cocina · Le gusta: Pasta");
    expect(writeLikes(prefs, [])).toBe("3 comidas al día · Cocina: Algo de cocina");
  });
  it("con gustos elegidos, solo quedan las alergias de verdad", () => {
    expect(readAllergies("Picante, Vegano, Marisco", "Le gusta: Pollo")).toEqual(["Marisco"]);
    expect(readAllergies("Vegetariano, Gluten", "3 comidas al día")).toEqual(["Vegetariano", "Gluten"]);
  });
  it("lo del antiguo cuadro libre sale como chip y se puede quitar", () => {
    expect(readLikes("Comida mediterránea, quinoa")).toEqual(["Comida mediterránea", "Quinoa"]);
    expect(writeLikes("Comida mediterránea, quinoa", ["Quinoa"])).toBe("Le gusta: Quinoa");
  });
});
