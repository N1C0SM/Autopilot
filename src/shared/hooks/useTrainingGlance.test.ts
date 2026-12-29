import { describe, expect, it } from "vitest";
import { lastSession, summarizeLogs } from "@/shared/hooks/useTrainingGlance";

const log = (exercise_name: string, logged_at: string, weight: string, reps = 10) => ({ exercise_name, logged_at, sets_completed: [{ weight, reps, done: true }] });

describe("resumen del entreno para Hoy", () => {
  const glance = summarizeLogs([log("Jalón", "2026-12-28", "60"), log("Remo", "2026-12-28", "50"), log("Jalón", "2026-12-20", "55"), log("Prensa", "2026-12-29", "100")], new Date(2026, 11, 29, 12));

  it("suma solo los kilos de esta semana y guarda el último peso", () => {
    expect(glance.weekKg).toBe(2100);
    expect(glance.lastKg["Jalón"]).toMatch(/^60/);
  });
  it("encuentra la última vez de una sesión por sus ejercicios", () => {
    expect(lastSession(glance, ["Jalón", "Remo", "Curl"])).toEqual({ day: "2026-12-28", kg: 1100 });
    expect(lastSession(glance, ["Hip thrust"])).toBeNull();
  });
});
