import { describe, expect, it } from "vitest";
import { muscleRanks, overallRank } from "./muscleRanks";

const marks = (...kg: number[]) => kg.map((value, i) => ({ date: `2026-12-0${i + 1}`, bestEstimated1RmKg: value }));

describe("muscleRanks", () => {
  it("takes the best level of each muscle's exercises, measured against the first mark", () => {
    const ranks = muscleRanks({ "Press banca": marks(80, 100), "Aperturas en polea": marks(20, 20), "Jalón al pecho": marks(50, 55) });
    expect(ranks.Pecho).toBe(2);
    expect(ranks.Espalda ?? ranks.Dorsales).toBe(1);
    // Los que solo ayudan cuentan como trabajados, sin subir de nivel.
    expect(ranks.Tríceps).toBe(0);
    expect(overallRank({ Pecho: 2, Espalda: 1 })).toBe(2);
    expect(overallRank({})).toBeNull();
  });

  it("sin kilos, sube con las repeticiones y una sola sesión ya marca el músculo", () => {
    const reps = (...values: number[]) => values.map((topReps, i) => ({ date: `2026-12-0${i + 1}`, bestEstimated1RmKg: null, topReps }));
    expect(muscleRanks({ "Press banca": reps(12) }).Pecho).toBe(0);
    expect(muscleRanks({ "Press banca": reps(10, 15) }).Pecho).toBe(1);
  });
});
