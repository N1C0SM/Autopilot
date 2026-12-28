import { describe, expect, it } from "vitest";
import { existsSync } from "node:fs";
import { figureImage, figureSlug } from "./bundledFigure";
import { pickExerciseImage } from "./exerciseLightMedia";
import { isAnimatedImage } from "./exerciseDrive";
import { isArtwork } from "./exerciseArtwork";

const LIBRARY = ["Jalón al pecho con agarre ancho", "Remo con pecho apoyado", "Remo unilateral en polea", "Gemelos", "Elevación lateral en polea",
  "Pájaros en máquina", "Curl femoral", "Curl femoral sentado", "Peso muerto rumano", "Press horizontal en barra", "Peck Deck",
  "Press horizontal en máquina", "Press inclinado con mancuernas", "Press inclinado en máquina", "Extensión de cuádriceps", "Prensa",
  "Serratus punches", "Extensión de tríceps con cuerda",
  "Press horizontal con mancuernas", "Elevación lateral con mancuernas", "Remo en polea"];

describe("figuras propias", () => {
  it.each(LIBRARY)("%s tiene animación y miniatura en oscuro y en claro", (name) => {
    for (const url of [figureImage(name, false, true), figureImage(name, false, false), figureImage(name, true, false)]) {
      expect(url).toBeTruthy();
      expect(existsSync(`public${url}`)).toBe(true);
    }
  });
  it("no asigna una figura que no es la suya", () => {
    for (const name of ["Press inclinado con barra", "Hack squat", "Sentadilla búlgara", "Elevación lateral en máquina", "Face pulls", "constructor", ""])
      expect(figureSlug(name)).toBeNull();
  });
  it("manda sobre la imagen antigua, y solo la grande cuenta como animación", () => {
    const hero = pickExerciseImage(undefined, "Prensa", "vieja.png", true, true);
    const mini = pickExerciseImage(undefined, "Prensa", "vieja.png", true, false);
    expect([hero, mini]).toEqual(["/figuras/prensa.webp", "/figuras/mini/prensa-l.webp"]);
    expect([isAnimatedImage(hero), isAnimatedImage(mini)]).toEqual([true, false]);
    expect(isArtwork(mini)).toBe(true);
  });
});
