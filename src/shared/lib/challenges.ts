import { addDays, longestStreak, toYmd, type HabitAchievement } from "@/shared/lib/habit";
import type { ExerciseHistoryEntry } from "@/shared/lib/workoutMetrics";

type History = Record<string, ExerciseHistoryEntry[]>;
export type ChallengeKind = "kg" | "reps" | "sessions" | "volume" | "streak" | "manual";
/** Un reto tuyo: lo mide la app con tus series (o lo marcas tú, en `manual`). `from`, desde cuándo cuentan entrenos y kilos. */
export interface Challenge { id: string; title: string; kind: ChallengeKind; target: number; exercise: string | null; from: string; done: string | null }
export type ChallengeDraft = Omit<Challenge, "id" | "from" | "done">;
/** Los que se pueden tener a la vez sin hacer. */
export const MAX_CHALLENGES = 5;

const number = (n: number) => n.toLocaleString("es-ES", { maximumFractionDigits: 1, useGrouping: true });
const plain = (text: string) => ` ${text.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/[^a-z0-9,.]+/g, " ").trim()} `;

/** Cuánto llevas. Mismos cálculos que `Challenge.value` en la app. */
export function challengeValue(c: Pick<Challenge, "kind" | "exercise" | "from" | "target" | "done">, history: History): number {
  if (c.done) return c.target;
  const own = c.exercise ? history[c.exercise] ?? [] : [];
  const since = Object.values(history).flat().filter((e) => e.date.slice(0, 10) >= c.from);
  switch (c.kind) {
    case "kg": return Math.max(0, ...own.map((e) => e.topKg ?? 0));
    case "reps": return Math.max(0, ...own.map((e) => e.topReps ?? 0));
    case "sessions": return new Set(since.map((e) => e.date.slice(0, 10))).size;
    case "volume": return since.reduce((sum, e) => sum + e.volumeKg, 0);
    case "streak": return longestStreak(new Set(Object.values(history).flat().map((e) => e.date.slice(0, 10))));
    case "manual": return 0;
  }
}
const UNITS: Record<ChallengeKind, [string, string]> = { kg: ["kg", "kg"], reps: ["repetición", "repeticiones"], sessions: ["entreno", "entrenos"], volume: ["kg", "kg"], streak: ["semana", "semanas"], manual: ["", ""] };
/** «80 de 100 kg». */
export const challengeProgress = (c: Challenge, value: number): string =>
  c.kind === "manual" ? "Márcalo tú cuando lo consigas" : `${number(Math.min(Math.floor(value * 10) / 10, c.target))} de ${number(c.target)} ${UNITS[c.kind][c.target === 1 ? 0 : 1]}`;

/** Un reto conseguido es una medalla más. */
export const challengeMedal = (c: ChallengeDraft & { id: string }): HabitAchievement => ({
  id: c.id, title: c.title, target: c.target,
  detail: c.kind === "manual" ? "Tu reto" : `${number(c.target)} ${UNITS[c.kind][c.target === 1 ? 0 : 1]}${c.exercise ? ` en ${c.exercise}` : ""}`,
  kind: c.kind === "sessions" || c.kind === "volume" || c.kind === "streak" ? c.kind : "level",
  badge: c.kind === "manual" ? "✓" : c.kind === "volume" && c.target >= 1000 ? `${number(c.target / 1000)} t` : number(c.target),
});

/** Pone fecha a los que ya están; devuelve también cuáles son nuevos. */
export function settleChallenges(list: Challenge[], history: History, today: string): { list: Challenge[]; fresh: Challenge[] } {
  const fresh: Challenge[] = [];
  const next = list.map((c) => {
    if (c.done || c.kind === "manual" || challengeValue(c, history) < c.target) return c;
    const done = { ...c, done: today };
    fresh.push(done);
    return done;
  });
  return { list: next, fresh };
}

/** Lo que has escrito, hecho reto: «100 kg en press banca», «20 entrenos», «12 dominadas». Lo que no se puede medir lo marcas tú. */
export function parseChallenge(input: string, exercises: string[]): ChallengeDraft | null {
  const text = input.replace(/\s+/g, " ").trim().slice(0, 60);
  if (text.length < 3) return null;
  const title = text[0].toUpperCase() + text.slice(1), said = plain(text);
  const found = said.match(/\d{1,3}(?:\.\d{3})+|\d+(?:[.,]\d+)?/)?.[0];
  const amount = found ? Number(/^\d{1,3}(\.\d{3})+$/.test(found) ? found.replace(/\./g, "") : found.replace(",", ".")) : 0;
  const manual: ChallengeDraft = { title, kind: "manual", target: 1, exercise: null };
  if (!(amount > 0) || amount > 10_000_000) return manual;
  // El ejercicio: el nombre del que más palabras has dicho; con todas, mejor.
  let exercise: string | null = null, top = 0;
  for (const name of [...new Set(exercises)]) {
    const words = plain(name).trim().split(" ").filter((w) => w.length > 3);
    const hits = words.filter((w) => said.includes(` ${w}`) || said.includes(` ${w.replace(/s$/, "")} `)).length;
    const score = words.length ? hits + hits / words.length : 0;
    if (hits > 0 && (hits === words.length || hits >= 2) && score > top) { exercise = name; top = score; }
  }
  if (/ tonelada/.test(said)) return { title, kind: "volume", target: amount * 1000, exercise: null };
  if (/ (kg|kgs|kilo|kilos) | \d+kgs? /.test(said)) {
    if (exercise) return { title, kind: "kg", target: amount, exercise };
    return / (mover|levantar|total|volumen|muevo|levanto) /.test(said) ? { title, kind: "volume", target: amount, exercise: null } : manual;
  }
  const whole = Math.round(amount);
  if (/ (entreno|entrenos|entrenar|sesion|sesiones) /.test(said) && !/ semana/.test(said)) return { title, kind: "sessions", target: whole, exercise: null };
  if (/ semanas? /.test(said) && / (racha|seguid|sin fallar|sin parar)/.test(said)) return { title, kind: "streak", target: whole, exercise: null };
  return exercise ? { title, kind: "reps", target: whole, exercise } : manual;
}

/** Tres retos hechos a tu medida con lo que entrenas; los que ya tienes no se repiten. */
export function suggestChallenges(history: History, active: Challenge[], today: string): ChallengeDraft[] {
  const out: ChallengeDraft[] = [];
  const ranked = Object.entries(history).sort((a, b) => b[1].length - a[1].length || a[0].localeCompare(b[0]));
  // El siguiente peso redondo de lo que más haces.
  const lift = ranked.find(([name, list]) => list.some((e) => (e.topKg ?? 0) > 0) && !active.some((c) => !c.done && c.kind === "kg" && c.exercise === name));
  if (lift) {
    const kg = Math.max(...lift[1].map((e) => e.topKg ?? 0)), step = kg < 40 ? 5 : 10;
    let target = Math.floor(kg / step) * step + step;
    if (target - kg < step / 4) target += step;
    out.push({ title: `${number(target)} kg en ${lift[0]}`, kind: "kg", target, exercise: lift[0] });
  }
  // Un mes a tu ritmo, y uno más por semana.
  const from = toYmd(addDays(-27, new Date(`${today}T12:00:00`)));
  const month = new Set(Object.values(history).flat().map((e) => e.date.slice(0, 10)).filter((d) => d >= from && d <= today)).size;
  const sessions = Math.min(20, Math.max(8, month + 4));
  if (!active.some((c) => !c.done && c.kind === "sessions")) out.push({ title: `${sessions} entrenos más`, kind: "sessions", target: sessions, exercise: null });
  const free = ranked.find(([name, list]) => list.every((e) => !(e.topKg ?? 0)) && list.some((e) => e.topReps) && !active.some((c) => !c.done && c.kind === "reps" && c.exercise === name));
  if (free) {
    const target = Math.max(...free[1].map((e) => e.topReps ?? 0)) + 3;
    out.push({ title: `${target} repeticiones de ${free[0]}`, kind: "reps", target, exercise: free[0] });
  } else if (!active.some((c) => !c.done && c.kind === "streak")) {
    const best = longestStreak(new Set(Object.values(history).flat().map((e) => e.date.slice(0, 10))));
    const target = [2, 4, 8, 12, 16, 26, 52].find((n) => n > best) ?? best + 4;
    out.push({ title: `${target} semanas seguidas`, kind: "streak", target, exercise: null });
  }
  return out;
}
