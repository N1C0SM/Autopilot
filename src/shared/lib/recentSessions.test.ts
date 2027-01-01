import { describe, expect, it } from "vitest";
import { buildRecentSessions, sessionDay } from "./recentSessions";

const set = (reps: number, weight: string, extra = {}) => ({ reps, weight, done: true, ...extra });

describe("buildRecentSessions", () => {
  it("agrupa por día, suma lo hecho sin calentamiento y pone el nombre de la rutina", () => {
    const [last, before] = buildRecentSessions([
      { exercise_name: "Press banca", day_label: "Lunes", logged_at: "2026-12-21", sets_completed: [set(10, "50")] },
      { exercise_name: "Press banca", day_label: "Martes", logged_at: "2026-12-28", sets_completed: [set(12, "20", { isWarmup: true }), set(8, "62,5"), set(10, "60"), { reps: 5, weight: "90", done: false }] },
      { exercise_name: "Fondos", day_label: "Martes", logged_at: "2026-12-28", sets_completed: [set(12, "")] },
    ], [{ name: "Push", exercises: ["Press banca", "Aperturas"] }]);
    expect(last).toMatchObject({ date: "2026-12-28", title: "Push", sets: 3, volumeKg: 1100 });
    expect(last.exercises.map((exercise) => exercise.best)).toEqual(["62,5\u00a0kg\u00a0×\u00a08", "12\u00a0reps"]);
    expect(before.date).toBe("2026-12-21");
  });

  it("sin parecido con la rutina se llama «Entreno» y lo vacío no sale", () => {
    const sessions = buildRecentSessions([
      { exercise_name: "Plancha", day_label: "Lunes", logged_at: "2026-12-21", sets_completed: [set(30, "0")] },
      { exercise_name: "Curl", day_label: "Lunes", logged_at: "2026-12-20", sets_completed: [] },
    ], [{ name: "Push", exercises: ["Press banca"] }]);
    expect(sessions).toHaveLength(1);
    expect(sessions[0].title).toBe("Entreno");
  });

  it("si dos sesiones comparten lo mismo, es la del día con que se guardó", () => {
    const plans = [{ day: "Lunes", name: "Full Body A", exercises: ["Press banca", "Remo"] }, { day: "Viernes", name: "Full Body C", exercises: ["Press banca"] }];
    const [session] = buildRecentSessions([{ exercise_name: "Press banca", day_label: "Viernes", logged_at: "2026-12-30", sets_completed: [set(4, "")] }], plans);
    expect(session.title).toBe("Full Body C");
  });

  it("dice el día como lo dirías", () => {
    const now = new Date(2026, 11, 29, 0, 30);
    expect(sessionDay("2026-12-29", now)).toBe("Hoy");
    expect(sessionDay("2026-12-28", now)).toBe("Ayer");
    expect(sessionDay("2026-12-21", now)).toBe("Lunes 21 dic");
  });
});
