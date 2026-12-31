import { describe, expect, it } from "vitest";
import { applyProgressionToPendingSets, getProgressionSuggestion, nextLoads, summarizePreviousSets } from "@/shared/lib/workoutProgression";

const exercise = { exercise_id: "1", name: "Press banca", series: 3, reps: 8, weight: "60", rest: "90 s" };

describe("getProgressionSuggestion", () => {
  it("raises the load a small step after hitting every target rep", () => {
    const result = getProgressionSuggestion(exercise, [
      { weight: "60", reps: 8, done: true },
      { weight: "60", reps: 9, done: true },
      { weight: "60", reps: 8, done: true },
    ]);
    expect(result).toMatchObject({ label: "Subir", weight: "62.5" });
    expect(result?.reason).toContain("prueba 62,5 kg");
  });

  describe("applyProgressionToPendingSets", () => {
    it("applies the suggested load only to unfinished sets", () => {
      const sets = [
        { weight: "62.5", reps: 8, done: false },
        { weight: "60", reps: 8, done: true },
        { weight: "60", reps: 8, done: false },
      ];

      expect(applyProgressionToPendingSets(sets, {
        label: "Subir",
        weight: "62.5",
        reason: "Sugerencia",
      })).toEqual([
        { weight: "62.5", reps: 8, done: false },
        { weight: "60", reps: 8, done: true },
        { weight: "62.5", reps: 8, done: false },
      ]);
    });

    it("adds one rep only to unfinished bodyweight sets", () => {
      const sets = [
        { weight: "", reps: 9, done: false },
        { weight: "", reps: 8, done: true },
      ];

      expect(applyProgressionToPendingSets(sets, {
        label: "Añadir rep",
        weight: "",
        reason: "Sugerencia",
      })).toEqual([
        { weight: "", reps: 10, done: false },
        { weight: "", reps: 8, done: true },
      ]);
    });
  });

  it("keeps the previous weight when target reps were missed", () => {
    const result = getProgressionSuggestion(exercise, [
      { weight: "60", reps: 8, done: true },
      { weight: "60", reps: 6, done: true },
      { weight: "60", reps: 8, done: true },
    ]);
    expect(result).toMatchObject({ label: "Repetir", weight: "60" });
  });

  it("does not increase the load when the last session has fewer than the prescribed sets", () => {
    const result = getProgressionSuggestion(exercise, [
      { weight: "60", reps: 10, done: true },
      { weight: "60", reps: 10, done: true },
    ]);

    expect(result).toMatchObject({ label: "Repetir", weight: "60" });
  });

  it("parses decimal-comma weights without truncating the suggested load", () => {
    const result = getProgressionSuggestion(exercise, [
      { weight: "60,5", reps: 8, done: true },
      { weight: "60,5", reps: 8, done: true },
      { weight: "60,5", reps: 8, done: true },
    ]);

    // La coma se lee como decimal (60,5 → 60.5), no se trunca a 60 ni a 605.
    expect(result).toMatchObject({ label: "Subir", weight: "63" });
  });

  it("ignores invalid weights instead of suggesting an unsafe load", () => {
    const result = getProgressionSuggestion(exercise, [
      { weight: "60kg", reps: 10, done: true },
      { weight: "60", reps: 8, done: true },
      { weight: "60", reps: 8, done: true },
    ]);

    expect(result).toMatchObject({ label: "Repetir", weight: "60" });
  });

  it("adds one rep per set for bodyweight exercises after meeting the target", () => {
    const result = getProgressionSuggestion(
      { ...exercise, weight: "" },
      [
        { weight: "", reps: 8, done: true },
        { weight: "", reps: 9, done: true },
        { weight: "", reps: 8, done: true },
      ],
    );

    expect(result).toMatchObject({ label: "Añadir rep", weight: "" });
  });

  it("does not increase load after a very hard session", () => {
    const result = getProgressionSuggestion(exercise, [
      { weight: "60", reps: 8, done: true },
      { weight: "60", reps: 9, done: true },
      { weight: "60", reps: 8, done: true },
    ], 9);

    expect(result).toMatchObject({ label: "Mantener", weight: "60" });
  });

  it("holds progression until the working sets use a consistent load", () => {
    const result = getProgressionSuggestion(exercise, [
      { weight: "55", reps: 10, done: true },
      { weight: "60", reps: 10, done: true },
      { weight: "60", reps: 10, done: true },
    ]);

    expect(result).toMatchObject({ label: "Mantener", weight: "60" });
  });
});

describe("summarizePreviousSets", () => {
  it("resume reps reales y carga única con coma decimal", () => {
    expect(summarizePreviousSets([
      { weight: "22,5", reps: 8, done: true },
      { weight: "22.5", reps: 8, done: true },
      { weight: "22.5", reps: 7, done: true },
    ])).toBe("Última vez: 8 · 8 · 7 reps con 22,5 kg");
  });
  it("muestra rango si las cargas cambian e ignora series no hechas", () => {
    expect(summarizePreviousSets([
      { weight: "60", reps: 8, done: true },
      { weight: "65", reps: 6, done: true },
      { weight: "70", reps: 5, done: false },
    ])).toBe("Última vez: 8 · 6 reps con 60–65 kg");
  });
  it("sin carga externa y sin datos", () => {
    expect(summarizePreviousSets([{ weight: "", reps: 12, done: true }])).toBe("Última vez: 12 reps");
    expect(summarizePreviousSets(undefined)).toBeNull();
  });

  it("«La próxima vez»: del último entreno, primero lo que sube, sin calentamientos ni lo que no está en la rutina", () => {
    const done = (weight: string, reps: number) => Array.from({ length: 3 }, () => ({ weight, reps, done: true }));
    const row = (exercise_name: string, sets_completed: unknown, logged_at = "2026-12-31T10:00:00Z") => ({ exercise_name, sets_completed, logged_at });
    const plan = ["Press banca", "Remo", "Curl"].map((name) => ({ ...exercise, name }));
    expect(nextLoads([
      row("Remo", done("50", 6)), row("Press banca", [{ weight: "20", reps: 12, done: true, isWarmup: true }, ...done("60", 8)]), row("Curl", done("10", 8)),
      row("Prensa", done("100", 8)), row("Curl", done("30", 8), "2026-12-28T10:00:00Z"),
    ], plan)).toEqual([
      { name: "Press banca", text: "62,5\u00a0kg", raises: true }, { name: "Curl", text: "11,25\u00a0kg", raises: true }, { name: "Remo", text: "Repite\u00a050\u00a0kg", raises: false },
    ]);
    expect(nextLoads([], plan)).toEqual([]);
  });
});
