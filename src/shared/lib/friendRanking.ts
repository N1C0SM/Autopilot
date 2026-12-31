/** Un puesto del ranking de la semana (`get_friend_ranking`). */
export interface Ranked { user_id: string; name: string; workouts: number; is_me: boolean }

/** Puesto con empates: quien lleva los mismos días comparte número. */
export const rankOf = (list: Ranked[], item: Ranked) => 1 + list.filter((other) => other.workouts > item.workouts).length;
export const daysText = (n: number) => `${n} ${n === 1 ? "día" : "días"}`;

const firstName = (item: Ranked) => item.name.split(" ")[0];

/** Cómo vas y qué te falta, en una frase (`Ranked.line` en la app). */
export function rankingLine(list: Ranked[]): string {
  const me = list.find((item) => item.is_me);
  const others = list.filter((item) => !item.is_me);
  if (!me || !others.length) return "";
  if (list.every((item) => item.workouts === 0)) return "Nadie ha entrenado aún. Quien empiece se pone arriba.";
  const ahead = others.filter((item) => item.workouts > me.workouts).sort((a, b) => a.workouts - b.workouts || a.name.localeCompare(b.name))[0];
  if (ahead) return `Te ${ahead.workouts - me.workouts === 1 ? "falta" : "faltan"} ${daysText(ahead.workouts - me.workouts)} para alcanzar a ${firstName(ahead)}.`;
  const tied = others.filter((item) => item.workouts === me.workouts);
  if (tied.length) return tied.length === 1 ? `Vas primero, empatas con ${firstName(tied[0])}.` : "Vas primero, con empate.";
  return `Vas primero, con ${daysText(me.workouts - Math.max(...others.map((item) => item.workouts)))} de ventaja.`;
}

/** Lo que queda de semana, contando hoy. */
export const weekLeft = (now = new Date()): string => {
  const left = 7 - ((now.getDay() + 6) % 7);
  return left === 1 ? "Acaba hoy" : `Quedan ${left} días`;
};
