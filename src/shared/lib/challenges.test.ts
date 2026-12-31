import { describe, expect, it } from "vitest";
import { buildExerciseHistory } from "./workoutMetrics";
import { challengeProgress, challengeValue, parseChallenge, settleChallenges, suggestChallenges, type Challenge } from "./challenges";

const names = ["Press banca", "Press inclinado con mancuernas", "Dominadas", "Sentadilla"];
const log = (exercise_name: string, logged_at: string, weight: string, reps: number) => ({ exercise_name, logged_at, sets_completed: [{ done: true, weight, reps }] });
const history = buildExerciseHistory([log("Press banca", "2026-12-20", "80", 8), log("Press banca", "2026-12-28", "87,5", 1), log("Dominadas", "2026-12-28", "", 9)]);
const own = (over: Partial<Challenge>): Challenge => ({ id: "a", title: "x", kind: "kg", target: 100, exercise: "Press banca", from: "2026-12-25", done: null, ...over });

describe("retos", () => {
  it("entiende lo que escribes", () => {
    expect(parseChallenge("100 kg en press banca", names)).toEqual({ title: "100 kg en press banca", kind: "kg", target: 100, exercise: "Press banca" });
    expect(parseChallenge("hacer 12 dominadas", names)).toMatchObject({ kind: "reps", target: 12, exercise: "Dominadas" });
    expect(parseChallenge("20 entrenos", names)).toMatchObject({ kind: "sessions", target: 20 });
    expect(parseChallenge("mover 10.000 kg", names)).toMatchObject({ kind: "volume", target: 10000 });
    expect(parseChallenge("8 semanas seguidas", names)).toMatchObject({ kind: "streak", target: 8 });
    expect(parseChallenge("correr 5 km", names)).toMatchObject({ kind: "manual" });
    expect(parseChallenge("bajar 5 kg", names)).toMatchObject({ kind: "manual" });
    expect(parseChallenge("no", names)).toBeNull();
  });
  it("mide con tus series: el peso más alto, no el mejor cálculo", () => {
    expect(challengeValue(own({}), history)).toBe(87.5);
    expect(challengeProgress(own({}), 87.5)).toBe("87,5 de 100 kg");
    expect(challengeValue(own({ kind: "sessions", exercise: null }), history)).toBe(1);
  });
  it("lo conseguido se queda conseguido y se avisa una vez", () => {
    const first = settleChallenges([own({ target: 85 }), own({ id: "b" })], history, "2026-12-31");
    expect(first.fresh.map((c) => c.id)).toEqual(["a"]);
    expect(settleChallenges(first.list, {}, "2027-01-02").fresh).toEqual([]);
    expect(first.list[0].done).toBe("2026-12-31");
  });
  it("propone retos a tu medida y no repite los que tienes", () => {
    expect(suggestChallenges(history, [], "2026-12-31").map((c) => c.title)).toEqual(["90 kg en Press banca", "8 entrenos más", "12 repeticiones de Dominadas"]);
    expect(suggestChallenges(history, [own({}), own({ kind: "sessions" })], "2026-12-31").map((c) => c.kind)).toEqual(["reps"]);
    expect(suggestChallenges({}, [], "2026-12-31").map((c) => c.title)).toEqual(["8 entrenos más", "2 semanas seguidas"]);
  });
});
