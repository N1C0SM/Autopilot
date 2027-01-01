import { describe, expect, it } from "vitest";
import { getExerciseGuide } from "@/shared/lib/exerciseGuide";

const firstStep = (input: Parameters<typeof getExerciseGuide>[0]) => getExerciseGuide(input).steps[0];

describe("getExerciseGuide", () => {
  it("matches common exercises by name, accents and case aside", () => {
    expect(firstStep({ name: "Press banca pesado >85% 1RM" })).toMatch(/ojos bajo la barra/);
    expect(getExerciseGuide({ name: "Press banca pesado >85% 1RM" }).safety).toBeTruthy();
    expect(firstStep({ name: "Dominada con lastre 25kg+" })).toMatch(/Cuelga de la barra/);
    expect(firstStep({ name: "Sentadilla goblet" })).toMatch(/pegada al pecho/);
    expect(firstStep({ name: "Remo Yates" })).toMatch(/Espalda recta y pecho abierto/);
    expect(firstStep({ name: "Abdominales declinados con peso" })).toMatch(/banco declinado/);
    expect(firstStep({ name: "Hip Thrust con barra" })).toMatch(/parte alta de la espalda/);
    expect(firstStep({ name: "Advanced Tuck Back Lever" })).toMatch(/Calienta muñecas/);
  });

  it("prefers the specific rule over the general one", () => {
    expect(firstStep({ name: "Curl femoral tumbado" })).toMatch(/talones|rodilla alineada/);
    expect(firstStep({ name: "Jalón de tríceps en polea" })).toMatch(/codos/i);
    expect(firstStep({ name: "Jalón de tríceps en polea" })).not.toMatch(/rodillo/);
    expect(firstStep({ name: "Plancha abdominal" })).toMatch(/Antebrazos en el suelo/);
    expect(firstStep({ name: "Plancha tuck" })).toMatch(/Calienta muñecas/);
    expect(firstStep({ name: "Peso muerto rumano" })).toMatch(/rodillas ligeramente/);
  });

  it("falls back to the movement pattern, then the muscle group, then general advice", () => {
    expect(firstStep({ name: "Ejercicio raro", movementPattern: "Tirón" })).toMatch(/escápulas/);
    expect(firstStep({ name: "Ejercicio raro", muscleGroup: "Glúteos" })).toMatch(/espalda neutra/);
    const generic = getExerciseGuide({ name: "Ejercicio raro" });
    expect(generic.steps.length).toBeGreaterThan(0);
    expect(generic.cues.length).toBeGreaterThan(0);
  });

  // Los ejercicios publicados en la biblioteca: cada uno, con su propia técnica (nunca la genérica ni la de otro movimiento).
  it("gives every published exercise its own technique", () => {
    const published = ["Abductores en máquina", "Aductores en máquina", "Aperturas en polea", "Crunch en polea", "Curl de bíceps en polea", "Curl femoral", "Curl femoral sentado", "Curl martillo", "Elevación lateral con mancuernas", "Elevación lateral en polea", "Elevaciones de piernas", "Extensión de cuádriceps", "Extensión de tríceps con cuerda", "Extensión de tríceps por encima de la cabeza", "Gemelos", "Hip thrust", "Jalón al pecho con agarre ancho", "Pájaros en máquina", "Pájaros en polea", "Patada de glúteo en máquina", "Peck Deck", "Peso muerto rumano", "Plancha lateral", "Prensa", "Press horizontal con mancuernas", "Press horizontal en barra", "Press horizontal en máquina", "Press inclinado con mancuernas", "Press inclinado en máquina", "Press militar con mancuernas", "Pullover en polea", "Remo con pecho apoyado", "Remo en polea", "Remo unilateral en polea", "Sentadilla", "Serratus punches"];
    for (const name of published) {
      expect(getExerciseGuide({ name }), name).not.toBe(getExerciseGuide({ name: "Ejercicio raro" }));
    }
    expect(firstStep({ name: "Aductores en máquina", muscleGroup: "Aductores" })).toMatch(/por dentro de las rodillas/);
    expect(firstStep({ name: "Abductores en máquina", muscleGroup: "Abductores" })).toMatch(/por fuera de las rodillas/);
    expect(firstStep({ name: "Pájaros en polea" })).toMatch(/altura de los hombros/);
    expect(firstStep({ name: "Press banca inclinado con mancuernas" })).toMatch(/30°/);
  });
});
