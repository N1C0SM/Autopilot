import { describe, expect, it } from "vitest";
import { buildExerciseHistory } from "./workoutMetrics";
import { workoutWins } from "./workoutWins";
import { muscleSteps } from "./muscleRanks";
import { rankingLine, weekLeft, type Ranked } from "./friendRanking";

const log = (exercise_name: string, logged_at: string, weight: string, reps: number) => ({ exercise_name, logged_at, sets_completed: [{ done: true, weight, reps }] });
const wins = (old: ReturnType<typeof log>[], now: ReturnType<typeof log>[]) =>
  workoutWins(buildExerciseHistory(old), buildExerciseHistory([...old, ...now]), "2026-12-31");

describe("workoutWins", () => {
  it("el primer entreno da su logro y ningún récord inventado", () => {
    const first = wins([], [log("Press banca", "2026-12-31", "80", 5)]);
    expect(first.records).toEqual([]);
    expect(first.levels).toEqual([]);
    expect(first.achievements.map((a) => a.id)).toEqual(["s1"]);
  });
  it("un récord dice lo de antes, y el músculo que sube de nivel sale una vez", () => {
    const out = wins([log("Press banca", "2026-12-20", "80", 5)], [log("Press banca", "2026-12-31", "90", 5)]);
    expect(out.records).toEqual([{ name: "Press banca", value: "90 kg × 5", before: "80 kg × 5" }]);
    expect(out.levels).toEqual([{ muscle: "Pecho", level: 1 }]);
    expect(out.achievements).toEqual([]);
  });
  it("sin kilos cuentan las repeticiones, y hacer menos no es nada", () => {
    expect(wins([log("Dominadas", "2026-12-20", "", 8)], [log("Dominadas", "2026-12-31", "", 9)]).records[0]).toEqual({ name: "Dominadas", value: "9 reps", before: "8 reps" });
    expect(wins([log("Press banca", "2026-12-20", "80", 5)], [log("Press banca", "2026-12-31", "70", 5)])).toEqual({ records: [], levels: [], achievements: [] });
  });
});

describe("muscleSteps", () => {
  it("dice qué falta y en qué ejercicio", () => {
    const steps = muscleSteps(buildExerciseHistory([log("Press banca", "2026-12-20", "80", 5)]));
    expect(steps.Pecho.text).toMatch(/^A [\d,]+ kg de Plata en Press banca$/);
    expect(steps["Tríceps"].text).toBe("Entrénalo directo para subir");
    expect(muscleSteps(buildExerciseHistory([log("Dominadas", "2026-12-20", "", 8)])).Espalda?.text ?? "A 4 repeticiones de Plata en Dominadas").toBe("A 4 repeticiones de Plata en Dominadas");
  });
});

describe("rankingLine", () => {
  const list = (me: number, ...others: number[]): Ranked[] => [{ user_id: "me", name: "Nico", workouts: me, is_me: true }, ...others.map((workouts, i) => ({ user_id: `${i}`, name: ["Diego", "Marta"][i], workouts, is_me: false }))];
  it("dice cómo vas", () => {
    expect(rankingLine(list(2, 3, 5))).toBe("Te falta 1 día para alcanzar a Diego.");
    expect(rankingLine(list(3, 1))).toBe("Vas primero, con 2 días de ventaja.");
    expect(rankingLine(list(3, 3))).toBe("Vas primero, empatas con Diego.");
    expect(rankingLine(list(0, 0))).toBe("Nadie ha entrenado aún. Quien empiece se pone arriba.");
    expect(weekLeft(new Date("2026-12-31T12:00:00"))).toBe("Quedan 4 días");
    expect(weekLeft(new Date("2027-01-03T12:00:00"))).toBe("Acaba hoy");
  });
});
