import { describe, expect, it } from "vitest";
import { habitChallenge, habitStats, habitStreak, longestStreak, meetsChallenge, strengthLevel, unlockedAchievements, weeklyRecap } from "@/shared/lib/habit";
import { buildTrainingOverview } from "@/shared/lib/workoutMetrics";

// Viernes 23 oct 2026 (semana del lunes 19). Los mismos casos se han probado contra `Core/Habit.swift`.
const now = new Date(2026, 9, 23, 12);

describe("racha con comodín", () => {
  it("sigue viva si esta semana aún no hay entreno", () => {
    expect(habitStreak(["2026-10-14", "2026-10-07"], now)).toMatchObject({ weeks: 2, trainedThisWeek: false, freezeAvailable: true });
  });
  it("un comodín salva una semana en blanco y no suma", () => {
    expect(habitStreak(["2026-10-20", "2026-10-07", "2026-09-30"], now)).toEqual({ weeks: 3, trainedThisWeek: true, frozen: ["2026-10-12"], freezeAvailable: false });
  });
  it("dos semanas seguidas en blanco la cortan", () => {
    expect(habitStreak(["2026-10-20", "2026-09-30"], now).weeks).toBe(1);
  });
  it("solo hay un comodín por mes", () => {
    expect(habitStreak(["2026-10-27", "2026-10-13", "2026-09-29"], new Date(2026, 9, 28, 12)).weeks).toBe(2);
  });
  it("vacía y la más larga", () => {
    expect(habitStreak([], now).weeks).toBe(0);
    expect(longestStreak(["2026-10-07", "2026-09-30", "2026-09-23", "2026-07-01"])).toBe(3);
  });
  it("Progreso usa la misma regla", () => {
    const entry = (date: string) => ({ date, sessionLabel: date, volumeKg: 1, bestEstimated1RmKg: null, completedSets: 1, loadedSets: 1, reps: 1, bestSetLabel: null });
    expect(buildTrainingOverview({ Press: ["2026-10-20", "2026-10-07", "2026-09-30"].map(entry) }, 8, now).streakWeeks).toBe(3);
  });
});

describe("reto", () => {
  const previous = { B: [{ kg: 60, reps: 8 }, { kg: 62.5, reps: 6 }] };
  it("pide una repetición más que la mejor serie", () => {
    const target = habitChallenge(["A", "B"], previous)!;
    expect(target).toEqual({ exercise: "B", kg: 60, reps: 9 });
    expect(meetsChallenge({ kg: 60, reps: 9 }, target)).toBe(true);
    expect(meetsChallenge({ kg: 62.5, reps: 8 }, target)).toBe(true);
    expect(meetsChallenge({ kg: 60, reps: 8 }, target)).toBe(false);
  });
  it("descansa tras una sesión muy dura", () => expect(habitChallenge(["B"], previous, 9)).toBeNull());
});

it("niveles sobre tu primera marca", () => {
  expect(strengthLevel(100, 110)).toMatchObject({ name: "Plata", next: "Oro", remainingKg: 15 });
  expect(strengthLevel(80, 200)).toMatchObject({ name: "Diamante", next: null });
  expect(strengthLevel(0, 10)).toBeNull();
});

it("resumen de la semana anterior y logros", () => {
  const entries = [
    { exercise: "P", day: "2026-10-05", volumeKg: 100, best1Rm: 80 },
    { exercise: "P", day: "2026-10-13", volumeKg: 200, best1Rm: 82 },
    { exercise: "R", day: "2026-10-13", volumeKg: 50, best1Rm: null },
  ];
  expect(weeklyRecap(entries, now)).toEqual({ monday: "2026-10-12", sessions: 1, volumeKg: 250, previousVolumeKg: 100, records: ["P"], exercises: ["P", "R"] });
  expect(weeklyRecap(entries, new Date(2026, 9, 11, 12))?.monday).toBe("2026-10-05");
  expect(unlockedAchievements({ sessions: 10, volumeKg: 10_000, longestStreak: 4, bestLevel: 2 }).map((a) => a.id)).toEqual(["s1", "s10", "v10", "r4", "l2"]);
});

it("los logros con gracia salen de tus días", () => {
  const on = (day: string, exercise = "Remo", volumeKg = 100) => ({ day, exercise, volumeKg });
  // Lunes 7, sábado 12 y domingo 13 de diciembre; dos semanas y pico después, Nochevieja.
  const stats = habitStats([on("2026-12-07"), on("2026-12-12"), on("2026-12-13", "Prensa", 3000), on("2026-12-13", "Curl", 2000), on("2026-12-31")], -1);
  expect(stats).toMatchObject({ sessions: 4, volumeKg: 5300, feats: { f_lunes: 1, f_finde: 1, f_vuelta: 1, f_bestia: 5000, f_explora: 3, f_uvas: 1 } });
  expect(unlockedAchievements(stats).map((a) => a.id)).toEqual(["s1", "f_finde", "f_vuelta", "f_bestia", "f_uvas"]);
  expect(habitStats([on("2026-12-07"), on("2026-12-20")], -1).feats).toMatchObject({ f_vuelta: 0, f_finde: 0, f_uvas: 0 });
});
