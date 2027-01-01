import { describe, expect, it } from "vitest";
import { readFileSync } from "node:fs";
import { musclesForExercise } from "./muscleMapping";

/** La biblioteca real: cada ejercicio tiene que dar su músculo solo con el nombre, o no cuenta en Músculos. */
const LIBRARY: Record<string, string> = {
  "Abductores en máquina": "Abductores", "Aductores en máquina": "Aductores", "Aperturas en polea": "Pecho", "Crunch en polea": "Core",
  "Curl de bíceps en polea": "Bíceps", "Curl femoral": "Isquiotibiales", "Curl femoral sentado": "Isquiotibiales", "Curl martillo": "Bíceps",
  "Elevación lateral en polea": "Hombros", "Elevación lateral con mancuernas": "Hombros", "Elevaciones de piernas": "Core",
  "Extensión de cuádriceps": "Piernas", "Extensión de tríceps con cuerda": "Tríceps", "Extensión de tríceps por encima de la cabeza": "Tríceps",
  "Gemelos": "Gemelos", "Hip thrust": "Glúteos", "Jalón al pecho con agarre ancho": "Espalda", "Pájaros en máquina": "Hombros", "Pájaros en polea": "Hombros",
  "Patada de glúteo en máquina": "Glúteos", "Peck Deck": "Pecho", "Peso muerto rumano": "Isquiotibiales", "Plancha lateral": "Core", "Prensa": "Piernas",
  "Press horizontal en barra": "Pecho", "Press horizontal con mancuernas": "Pecho", "Press horizontal en máquina": "Pecho",
  "Press inclinado con mancuernas": "Pecho", "Press inclinado en máquina": "Pecho", "Press militar con mancuernas": "Hombros", "Pullover en polea": "Espalda",
  "Remo con pecho apoyado": "Espalda", "Remo en polea": "Espalda", "Remo unilateral en polea": "Espalda", "Sentadilla": "Piernas", "Serratus punches": "Serrato",
};

describe("musclesForExercise", () => {
  it.each(Object.entries(LIBRARY))("%s → %s", (name, muscle) => expect(musclesForExercise(name).primary).toEqual([muscle]));

  it("la app usa las mismas reglas y quita las tildes", () => {
    const web = readFileSync("src/shared/lib/muscleMapping.ts", "utf8"), app = readFileSync("native/Autopilot/Design/MuscleMapView.swift", "utf8");
    const rules = [...web.matchAll(/\{ test: \/(.+?)\/, primary/g)].map((m) => m[1]);
    expect(rules.length).toBeGreaterThan(15);
    expect([...app.matchAll(/ r\("(.+?)",/g)].map((m) => m[1])).toEqual(rules);
    expect(app).toContain("name.lowercased().folding(options: .diacriticInsensitive");
  });
});
