import { describe, expect, it } from "vitest";
import {
  buildExerciseIndex, currentExerciseName, exerciseGroupKey, identityOf, withExerciseAlias,
} from "@/shared/lib/exerciseIdentity";

const press = { id: "press", name: "Press de banca", altNames: ["Bench press"], image: "press.png" };
const squat = { id: "squat", name: "Sentadilla", altNames: [], image: "squat.png" };

describe("exerciseIdentity", () => {
  it("resuelve por id antes que por nombre y cae al nombre normalizado", () => {
    const index = buildExerciseIndex([press, squat]);
    expect(identityOf(index, { exercise_id: "squat", exercise_name: "Press de banca" })?.id).toBe("squat");
    expect(identityOf(index, { exercise_name: "  PRESS  de banca " })?.id).toBe("press");
    expect(identityOf(index, { exercise_name: "Bench press" })?.id).toBe("press");
    expect(identityOf(index, { exercise_name: "Ejercicio borrado" })).toBeNull();
  });

  it("muestra el nombre actual y no parte en dos un ejercicio renombrado", () => {
    // Un renombre guarda el nombre anterior como alias (con la tilde cambiada, también).
    const altNames = withExerciseAlias(press.altNames, "Press banca", press.name);
    const index = buildExerciseIndex([{ ...press, altNames }, squat]);
    const old = { exercise_name: "Press banca" };
    const now = { exercise_name: "Press de banca" };
    expect(currentExerciseName(index, old)).toBe("Press de banca");
    expect(exerciseGroupKey(index, old)).toBe(exerciseGroupKey(index, now));
    // Sin ficha en la biblioteca, el nombre guardado se conserva tal cual.
    expect(currentExerciseName(index, { exercise_name: "Dominadas" })).toBe("Dominadas");
    expect(exerciseGroupKey(index, { exercise_name: "Dominadas" })).toBe("name:dominadas");
  });

  it("el nombre propio manda sobre el alias de otra ficha y los alias no se repiten", () => {
    const other = { id: "other", name: "Otra", altNames: ["Sentadilla"], image: null };
    const index = buildExerciseIndex([other, squat]);
    expect(identityOf(index, { exercise_name: "Sentadilla" })?.id).toBe("squat");
    expect(withExerciseAlias(["Press banca", "Bench press"], "Press banca", "Press de banca")).toEqual(["Press banca", "Bench press"]);
    expect(withExerciseAlias([], "Press de banca", "Press de banca")).toEqual([]);
  });
});
