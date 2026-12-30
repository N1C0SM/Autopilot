import { describe, expect, it } from "vitest";
import type { DayPlan } from "@/shared/types/training";
import { flattenLibrary, groupLibrary, libraryMeta, ownSessions, replaceInPlan, routineFromDraft, routineFromWeek, routinePlan, type LibraryRoutine } from "./routineLibrary";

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

describe("rutinas propias completas", () => {
  const draft = { name: " Mi PPL ", cover: "https://x/foto.jpg", sessions: [
    { day: "Lunes", title: "Push", exercises: [{ name: "Press" }] }, { day: "Lunes", title: "Pull", exercises: [{ name: "Remo" }] },
  ] } as unknown as Parameters<typeof routineFromDraft>[1];

  it("del editor sale una rutina con su portada en todas las sesiones y sin días repetidos", () => {
    const r = routineFromDraft("p", draft);
    expect(r.name).toBe("Mi PPL");
    expect(r.sessions.map((x) => [x.day, x.day_title, x.cover_url])).toEqual([["Lunes", "Push", "https://x/foto.jpg"], ["Martes", "Pull", "https://x/foto.jpg"]]);
    expect(libraryMeta(r)).toBe("2 sesiones · Push, Pull");
  });

  it("al guardar la aplicada cambia en la semana sin tocar lo demás", () => {
    const padel = { day: "Martes", type: "actividad", sport: "Pádel" } as unknown as DayPlan;
    const next = replaceInPlan([s("Lunes", "p", "Vieja"), padel, s("Viernes", "p", "Vieja")], routineFromDraft("p", draft));
    expect(next?.map((x) => [x.day, x.type])).toEqual([["Lunes", "gimnasio"], ["Martes", "actividad"], ["Miércoles", "gimnasio"]]);
  });
});

describe("rutina propia fuera de la semana", () => {
  it("da a cada sesión una clave propia y sin repetir, en orden de semana", () => {
    const day = (name: string, title?: string) => ({ day: name, day_title: title, type: "gimnasio", muscle_focus: [], exercises: [] }) as unknown as LibraryRoutine["sessions"][number];
    const keys = ownSessions({ id: "r", name: "Mi PPL", sessions: [day("Viernes"), day("Lunes", "Push"), day("Miércoles", "Push")] } as LibraryRoutine).map((s) => s.day);
    expect(keys).toEqual(["Mi PPL · Push", "Mi PPL · Push 2", "Mi PPL · Sesión 3"]);
  });
});
