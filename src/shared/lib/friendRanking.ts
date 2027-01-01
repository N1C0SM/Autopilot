import { rivals } from "@/shared/lib/plusPerks";
import { supabase } from "@/shared/integrations/supabase/client";
import { toYmd } from "@/shared/lib/habit";

/** Un puesto del ranking de la semana (`get_friend_ranking`). */
export interface Ranked { user_id: string; name: string; workouts: number; is_me: boolean }

/** Puesto con empates: quien lleva los mismos días comparte número. */
export const rankOf = (list: Ranked[], item: Ranked) => 1 + list.filter((other) => other.workouts > item.workouts).length;
export const daysText = (n: number) => `${n} ${n === 1 ? "día" : "días"}`;
/** En qué se compite: los días que entrenas, los niveles que sumas entre todos tus músculos (Bronce, 1; Diamante, 5) o tus medallas. */
export type RankMetric = "days" | "muscles" | "medals";
export const RANK_METRICS: readonly { id: RankMetric; label: string; title: string; one: string; many: string; none: string }[] = [
  { id: "days", label: "Días", title: "", one: "día", many: "días", none: "Nadie ha entrenado aún. Quien empiece se pone arriba." },
  { id: "muscles", label: "Músculos", title: "Niveles de todos los músculos", one: "nivel", many: "niveles", none: "Nadie tiene niveles aún. Salen al entrenar." },
  { id: "medals", label: "Medallas", title: "Medallas ganadas", one: "medalla", many: "medallas", none: "Nadie tiene medallas aún. Quien gane la primera se pone arriba." },
];
const metricOf = (metric: RankMetric) => RANK_METRICS.find((item) => item.id === metric) ?? RANK_METRICS[0];
export const unitText = (metric: RankMetric, n: number) => (n === 1 ? metricOf(metric).one : metricOf(metric).many);

const firstName = (item: Ranked) => item.name.split(" ")[0];

/** Cómo vas y qué te falta, en una frase (`Ranked.line` en la app). */
export function rankingLine(list: Ranked[], metric: RankMetric = "days"): string {
  const count = (n: number) => `${n} ${unitText(metric, n)}`;
  const me = list.find((item) => item.is_me);
  const others = list.filter((item) => !item.is_me);
  if (!me || !others.length) return "";
  if (list.every((item) => item.workouts === 0)) return metricOf(metric).none;
  const ahead = others.filter((item) => item.workouts > me.workouts).sort((a, b) => a.workouts - b.workouts || a.name.localeCompare(b.name))[0];
  if (ahead) return `Te ${ahead.workouts - me.workouts === 1 ? "falta" : "faltan"} ${count(ahead.workouts - me.workouts)} para alcanzar a ${firstName(ahead)}.`;
  const tied = others.filter((item) => item.workouts === me.workouts);
  if (tied.length) return tied.length === 1 ? `Vas primero, empatas con ${firstName(tied[0])}.` : "Vas primero, con empate.";
  return `Vas primero, con ${count(me.workouts - Math.max(...others.map((item) => item.workouts)))} de ventaja.`;
}

/** Lo que queda de semana, contando hoy. */
export const weekLeft = (now = new Date()): string => {
  const left = 7 - ((now.getDay() + 6) % 7);
  return left === 1 ? "Acaba hoy" : `Quedan ${left} días`;
};

/** Los tres ranking: la semana, el mes y desde siempre. */
export type RankPeriod = "week" | "month" | "total";
export const RANK_PERIODS: readonly { id: RankPeriod; label: string; title: string }[] = [
  { id: "week", label: "Semana", title: "Esta semana" }, { id: "month", label: "Mes", title: "Este mes" }, { id: "total", label: "Siempre", title: "Desde siempre" },
];
export interface RankRow { user_id: string; is_me: boolean; week: number; month: number; total: number; last_week: number; /** Solo si el servidor ya los cuenta. */ muscles?: number; medals?: number }
export interface RankBoard { /** Falso: es de Plus y no llega ninguna cifra. */ plus: boolean; rows: RankRow[] }

/** De más a menos; a igualdad, por nombre. */
export const rankBy = (rows: RankRow[], period: RankPeriod, nameOf: (id: string) => string, metric: RankMetric = "days"): Ranked[] =>
  rows.map((row) => ({ user_id: row.user_id, is_me: row.is_me, name: nameOf(row.user_id), workouts: metric === "days" ? row[period] : row[metric] ?? 0 })).sort((a, b) => b.workouts - a.workouts || a.name.localeCompare(b.name));

/** Lo que queda del periodo, contando hoy; «Siempre» no acaba. */
export function periodLeft(period: RankPeriod, now = new Date()): string {
  if (period === "total") return "";
  if (period === "week") return weekLeft(now);
  const left = new Date(now.getFullYear(), now.getMonth() + 1, 0).getDate() - now.getDate() + 1;
  return left === 1 ? "Acaba hoy" : `Quedan ${left} días`;
}

/** Quién ganó la semana pasada; vacío si nadie entrenó (`RankBoard.lastWeek` en la app). */
export function lastWeekLine(rows: RankRow[], nameOf: (id: string) => string): string {
  const best = Math.max(0, ...rows.map((row) => row.last_week));
  if (!best || rows.length < 2) return "";
  const won = rows.filter((row) => row.last_week === best).sort((a, b) => Number(b.is_me) - Number(a.is_me) || nameOf(a.user_id).localeCompare(nameOf(b.user_id)));
  const who = (row: RankRow) => nameOf(row.user_id).split(" ")[0], mine = won[0].is_me;
  if (won.length === 1) return `La semana pasada ${mine ? "ganaste tú" : `ganó ${who(won[0])}`}, con ${daysText(best)}.`;
  if (won.length === 2) return `La semana pasada ${mine ? `empatasteis tú y ${who(won[1])}` : `empataron ${who(won[0])} y ${who(won[1])}`}, con ${daysText(best)}.`;
  return `La semana pasada empataron ${won.length} personas, con ${daysText(best)}.`;
}

/** `null` si el servidor aún no tiene la función: no se enseña nada. */
export async function loadBoard(group: string | null = null): Promise<RankBoard | null> {
  const rpc = supabase.rpc.bind(supabase) as unknown as (fn: string, args: Record<string, unknown>) => PromiseLike<{ data: unknown; error: unknown }>;
  const { data, error } = await rpc("social_ranking", { p_group: group, p_today: toYmd(new Date()) });
  return error || !data || typeof data !== "object" || !("plus" in data) ? null : data as RankBoard;
}

/** Lo que dice la tarjeta de Plus en lugar del ranking y la comparación (`SocialPlusCard` en la app). */
export const SOCIAL_PLUS = {
  title: "Ranking y músculos",
  friends: "Quién entrena más, quién sube más sus músculos y quién tiene más medallas.",
  group: "Quién va primero en días, en músculos y en medallas.",
  versus: "Compara tus músculos con los suyos, uno a uno.",
  button: "Ver Autopilot Plus",
} as const;

/** Con nombres, la tarjeta habla de vosotros (`SocialPlusCard.line` en la app). */
export const socialPlusLine = (where: "friends" | "group" | "versus", names: string[] = []): string => {
  const against = rivals(names);
  return !against || where === "group" ? SOCIAL_PLUS[where]
    : where === "versus" ? `${against}: quién gana en cada músculo y por cuántos niveles.`
      : `${against}: quién entrena más, quién gana en cada músculo y quién tiene más medallas.`;
};
