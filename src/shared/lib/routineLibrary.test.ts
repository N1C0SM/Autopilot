import { describe, expect, it } from "vitest";
import type { DayPlan } from "@/shared/types/training";
import { flattenLibrary, groupLibrary, routineFromWeek, routinePlan } from "./routineLibrary";

const s = (day: string, id: string, name: string, extra: Partial<DayPlan> = {}) =>
  ({ day, type: "gimnasio", routine_id: id, routine_name: name, exercises: [{ name: "Press", series: 3, reps: 8 }], ...extra }) as unknown as DayPlan;

describe("routineLibrary", () => {
  it("agrupa por routine_id y vuelve a aplanar igual", () => {
    const raw = [s("Lunes", "a", "PPL"), s("Martes", "b", "Torso"), s("Miércoles", "a", "PPL")];
    const lib = groupLibrary(raw);
    expect(lib.map((r) => [r.id, r.sessions.length])).toEqual([["a", 2], ["b", 1]]);
    expect(flattenLibrary(lib).map((p) => p.routine_id)).toEqual(["a", "a", "b"]);
  });

  it("aplicar deja solo la rutina, propia y sin días repetidos", () => {
    const plan = routinePlan({ id: "a", name: "PPL", sessions: [s("Lunes", "a", "PPL"), s("Lunes", "a", "PPL"), s("Otro", "a", "PPL")] });
    expect(plan.map((p) => p.day)).toEqual(["Lunes", "Martes", "Miércoles"]);
    expect(plan.every((p) => p.custom === true && p.routine_id === "a")).toBe(true);
  });

  it("guardar la semana ignora descansos y actividades", () => {
    const week = [s("Lunes", "x", "A"), { day: "Martes", type: "descanso" } as unknown as DayPlan];
    const r = routineFromWeek(week, "  Mi semana ", "id1");
    expect(r?.name).toBe("Mi semana");
    expect(r?.sessions.map((p) => p.day)).toEqual(["Lunes"]);
    expect(routineFromWeek([], "x", "id2")).toBeNull();
  });

  it("tolera datos raros", () => {
    expect(groupLibrary(null)).toEqual([]);
    expect(groupLibrary([1, { day: 2 }])).toEqual([]);
  });
});
