import { expect, it } from "vitest";
import { routinePrint, twinRoutine } from "@/shared/lib/routineShares";
import type { DayPlan } from "@/shared/types/training";

const day = (key: string, name: string, extra = {}) => ({ day: key, type: "gimnasio", exercises: [{ exercise_id: "", name, series: 3, reps: "10", weight: "80", rest: "90s", ...extra }] }) as unknown as DayPlan;

it("dos rutinas con los mismos ejercicios, series y repeticiones son la misma", () => {
  const mine = [{ id: "a", name: "PPL", sessions: [day("Lunes", "Press banca"), day("Martes", "Remo")] }];
  expect(twinRoutine(mine, [day("Jueves", " remo", { weight: "5" }), day("Viernes", "Press banca")])?.name).toBe("PPL");
  expect(twinRoutine(mine, mine[0].sessions, "a")).toBeNull();
  expect(twinRoutine(mine, [day("Lunes", "Press banca", { series: 4 }), day("Martes", "Remo")])).toBeNull();
  expect(routinePrint([])).toBe("");
});
