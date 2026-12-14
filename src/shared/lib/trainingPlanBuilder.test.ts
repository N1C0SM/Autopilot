import { describe, expect, it } from "vitest";
import { fallbackExerciseCandidates } from "../../../supabase/functions/_shared/exercise-selection";
import { getGymSplit } from "../../../supabase/functions/_shared/training-split";

describe("generación inicial desde el onboarding", () => {
  it("usa ejercicios aprobados de otros músculos si la biblioteca no cubre el grupo elegido", () => {
    const library = {
      "Otro grupo": [
        { id: "body", name: "Flexiones", exercise_type: "Calistenia", level: 1 },
        { id: "machine", name: "Prensa", exercise_type: "Gimnasio", level: 1 },
        { id: "advanced", name: "Dominada avanzada", exercise_type: "Calistenia", level: 3 },
      ],
    };

    expect(fallbackExerciseCandidates(library, "Calistenia", 1).map((exercise) => exercise.id)).toEqual(["body"]);
    expect(fallbackExerciseCandidates(library, "Gimnasio", 1).map((exercise) => exercise.id)).toEqual(["machine"]);
  });

  it("respeta Full Body, Torso/Pierna y PPL, y mantiene una semana equilibrada con dos días", () => {
    expect(getGymSplit(3, null, "full_body").map((day) => day.name)).toEqual([
      "Full Body A", "Full Body B", "Full Body C",
    ]);
    expect(getGymSplit(4, null, "torso_pierna").map((day) => day.name)).toEqual([
      "Torso A", "Pierna A", "Torso B", "Pierna B",
    ]);
    const twoDayPpl = getGymSplit(2, null, "ppl");
    expect(twoDayPpl.map((day) => day.name)).toEqual(["PPL · Empuje y pierna", "PPL · Tirón y pierna"]);
    expect(twoDayPpl.every((day) => day.muscles.includes("Piernas"))).toBe(true);
  });

  it("sigue priorizando los músculos detectados por el perfil", () => {
    const split = getGymSplit(3, { priorityMuscles: ["Tríceps"] }, "full_body");
    expect(split[0].muscles).toContain("Tríceps");
  });
});
