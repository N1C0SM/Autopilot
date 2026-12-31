import { describe, expect, it } from "vitest";
import { buildLightMediaMap, pickExerciseImage } from "./exerciseLightMedia";

const rows = [
  { kind: "image", url: "https://x/claro.png", source: "modo-claro", exercises: { name: "Press landmine" } },
  { kind: "loop", url: "https://x/claro.apng", source: "modo-claro", exercises: { name: "Press landmine" } },
  { kind: "image", url: "https://x/oscuro.png", source: "modo-oscuro", exercises: { name: "Press landmine" } },
  { kind: "loop", url: "https://x/unica.apng", source: "transparente", exercises: { name: "Sentadilla búlgara" } },
];
const map = buildLightMediaMap(rows);
const fallback = "https://x/image_url.jpg";

describe("la imagen del ejercicio por apariencia", () => {
  it("en listas manda la miniatura de la apariencia y en la ficha su animación", () => {
    expect(pickExerciseImage(map, "Press landmine", fallback, true, false)).toBe("https://x/claro.png");
    expect(pickExerciseImage(map, "Press landmine", fallback, false, false)).toBe("https://x/oscuro.png");
    expect(pickExerciseImage(map, "Press landmine", fallback, true, true)).toBe("https://x/claro.apng");
  });

  it("la versión única se ve también en listas: nunca la silueta si hay algún medio", () => {
    expect(pickExerciseImage(map, "Sentadilla búlgara", fallback, true, false)).toBe("https://x/unica.apng");
    expect(pickExerciseImage(map, "Sentadilla búlgara", fallback, false, true)).toBe("https://x/unica.apng");
  });

  it("sin ningún medio, la imagen de siempre (`image_url`)", () => {
    expect(pickExerciseImage(map, "Remo", fallback, true, false)).toBe(fallback);
    expect(pickExerciseImage(undefined, "Remo", fallback, true, false)).toBe(fallback);
    expect(pickExerciseImage(map, undefined, fallback, true, false)).toBe(fallback);
  });
});
