import { describe, expect, it } from "vitest";
import { isScheduledRestDay, nextRoutineDay } from "@/shared/lib/routineOrder";

describe("nextRoutineDay", () => {
  it("recorre los días de la semana y vuelve de domingo a lunes", () => {
    expect(nextRoutineDay("Martes")).toBe("Miércoles");
    expect(nextRoutineDay("Domingo")).toBe("Lunes");
    expect(nextRoutineDay("Sin día")).toBeNull();
  });
});

describe("isScheduledRestDay", () => {
  it("only identifies an unplanned weekday as rest when the weekly plan has sessions", () => {
    expect(isScheduledRestDay([], "Martes")).toBe(false);
    expect(isScheduledRestDay([
      { day: "Lunes", type: "gimnasio", exercises: [{ exercise_id: "squat", name: "Sentadilla", series: 3, reps: 8, weight: "", rest: "90s" }] },
    ], "Martes")).toBe(true);
  });

  it("does not warn on a planned gym or activity day", () => {
    expect(isScheduledRestDay([
      { day: "Martes", type: "gimnasio", exercises: [{ exercise_id: "squat", name: "Sentadilla", series: 3, reps: 8, weight: "", rest: "90s" }] },
    ], "Martes")).toBe(false);
    expect(isScheduledRestDay([
      { day: "Martes", type: "actividad", sport: "Escalada" },
    ], "Martes")).toBe(false);
  });

  it("treats a gym day with no exercises as rest, and does not invent a rest plan for an empty week", () => {
    expect(isScheduledRestDay([
      { day: "Lunes", type: "gimnasio", exercises: [{ exercise_id: "squat", name: "Sentadilla", series: 3, reps: 8, weight: "", rest: "90s" }] },
      { day: "Martes", type: "gimnasio", exercises: [] },
    ], "Martes")).toBe(true);
    expect(isScheduledRestDay([{ day: "Martes", type: "gimnasio", exercises: [] }], "Martes")).toBe(false);
  });
});
