/**
 * Reglas del hábito (racha con comodín, reto, niveles, logros y resumen semanal). Puras, sin red:
 * las mismas que `native/Autopilot/Core/Habit.swift`; si cambia una, cambia la otra.
 */

/** A mediodía: ningún cambio de hora mueve el día. */
const parse = (ymd: string) => {
  const [y, m, d] = ymd.slice(0, 10).split("-").map(Number);
  return new Date(y, m - 1, d, 12);
};
export const toYmd = (date: Date) =>
  `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, "0")}-${String(date.getDate()).padStart(2, "0")}`;
export const addDays = (n: number, date: Date) => {
  const next = new Date(date);
  next.setDate(next.getDate() + n);
  return next;
};
const mondayOf = (date: Date) => {
  const day = parse(toYmd(date));
  return addDays(-((day.getDay() + 6) % 7), day);
};

/** Lunes («yyyy-MM-dd») de la semana de ese día. */
export const mondayKey = (ymd: string) => toYmd(mondayOf(parse(ymd)));

export interface HabitStreak {
  /** Semanas entrenadas (las que salva el comodín no suman). */
  weeks: number;
  trainedThisWeek: boolean;
  /** Lunes de las semanas que ha salvado un comodín. */
  frozen: string[];
  /** Queda el comodín del mes de esta semana. */
  freezeAvailable: boolean;
}

/**
 * Semanas seguidas con al menos un entreno. Un comodín por mes salva una semana en blanco
 * (enfermedad, viaje); dos seguidas la cortan siempre.
 */
export function habitStreak(days: Iterable<string>, now: Date = new Date()): HabitStreak {
  return streakOfWeeks(trainedWeeks(days), now);
}

const trainedWeeks = (days: Iterable<string>) => new Set([...days].map((day) => toYmd(mondayOf(parse(day)))));

function streakOfWeeks(trained: Set<string>, now: Date): HabitStreak {
  const thisMonday = mondayOf(now);
  const thisKey = toYmd(thisMonday);
  const trainedThisWeek = trained.has(thisKey);
  const usedMonths = new Set<string>();
  let frozen: string[] = [];
  let weeks = 0;
  for (let cursor = trainedThisWeek ? thisMonday : addDays(-7, thisMonday); ; cursor = addDays(-7, cursor)) {
    const key = toYmd(cursor);
    if (trained.has(key)) { weeks += 1; continue; }
    const month = key.slice(0, 7);
    if (usedMonths.has(month) || !trained.has(toYmd(addDays(-7, cursor)))) break;
    usedMonths.add(month);
    frozen.push(key);
  }
  if (weeks === 0) frozen = [];
  return { weeks, trainedThisWeek, frozen, freezeAvailable: !frozen.some((key) => key.startsWith(thisKey.slice(0, 7))) };
}

/** La racha más larga de todo el historial, con la misma regla. */
export const longestStreak = (days: Iterable<string>) => {
  const weeks = trainedWeeks(days);
  return Math.max(0, ...[...weeks].map((week) => streakOfWeeks(weeks, parse(week)).weeks));
};

export interface HabitMark { kg: number; reps: number }
export interface HabitChallenge extends HabitMark { exercise: string }

const oneRepMax = (kg: number, reps: number) => kg * (1 + reps / 30);

/**
 * Una repetición más que la mejor serie de la última vez, en el primer ejercicio con historial. Tras una
 * sesión muy dura (RPE ≥ 9) no hay reto: toca recuperar.
 */
export function habitChallenge(exercises: string[], previous: Record<string, HabitMark[]>, previousRpe?: number | null): HabitChallenge | null {
  if (previousRpe != null && previousRpe >= 9) return null;
  for (const exercise of exercises) {
    const sets = (previous[exercise] ?? []).filter((set) => set.reps > 0);
    if (!sets.length) continue;
    const best = sets.reduce((a, b) => {
      const x = oneRepMax(a.kg, a.reps);
      const y = oneRepMax(b.kg, b.reps);
      return y > x || (y === x && b.reps > a.reps) ? b : a;
    });
    return { exercise, kg: best.kg, reps: best.reps + 1 };
  }
  return null;
}

/** Superado con ese peso y repeticiones, o con otra combinación que valga lo mismo o más. */
export function meetsChallenge(set: HabitMark, target: HabitChallenge): boolean {
  if (set.reps <= 0) return false;
  if (target.kg <= 0) return set.kg > 0 || set.reps >= target.reps;
  return oneRepMax(set.kg, set.reps) + 1e-9 >= oneRepMax(target.kg, target.reps);
}

/** Lo que has mejorado tu 1RM estimado desde tu primera marca: no compara con nadie ni con tablas ajenas. */
export const LEVELS = [
  { name: "Bronce", ratio: 1 }, { name: "Plata", ratio: 1.1 }, { name: "Oro", ratio: 1.25 },
  { name: "Platino", ratio: 1.5 }, { name: "Diamante", ratio: 2 },
] as const;

export interface StrengthLevel {
  index: number;
  name: string;
  next: string | null;
  /** Kg de 1RM estimado que faltan, redondeados hacia arriba al medio kilo. */
  remainingKg: number;
  /** Avance hacia el siguiente nivel, 0–1. */
  progress: number;
}

export function strengthLevel(first: number, best: number): StrengthLevel | null {
  if (!(first > 0) || !(best > 0)) return null;
  const ratio = best / first + 1e-9;
  let index = 0;
  LEVELS.forEach((level, i) => { if (ratio >= level.ratio) index = i; });
  const next = LEVELS[index + 1];
  if (!next) return { index, name: LEVELS[index].name, next: null, remainingKg: 0, progress: 1 };
  const from = first * LEVELS[index].ratio;
  const to = first * next.ratio;
  return {
    index, name: LEVELS[index].name, next: next.name,
    remainingKg: Math.ceil((to - best) * 2 - 1e-9) / 2,
    progress: Math.min(1, Math.max(0, (best - from) / (to - from))),
  };
}

export interface HabitStats { sessions: number; volumeKg: number; longestStreak: number; bestLevel: number; /** Los logros con gracia, por su id. */ feats?: Record<string, number> }
type AchievementKind = "sessions" | "volume" | "streak" | "level" | "feat";
export interface HabitAchievement { id: string; title: string; detail: string; kind: AchievementKind; target: number; /** Lo que pone la medalla de un reto tuyo. */ badge?: string }

export const ACHIEVEMENTS: HabitAchievement[] = [
  { id: "s1", title: "Ya eres de los nuestros", detail: "Tu primer entreno", kind: "sessions", target: 1 },
  { id: "s10", title: "Esto va en serio", detail: "10 entrenos", kind: "sessions", target: 10 },
  { id: "s25", title: "Cliente fijo", detail: "25 entrenos", kind: "sessions", target: 25 },
  { id: "s50", title: "Como en casa", detail: "50 entrenos", kind: "sessions", target: 50 },
  { id: "s100", title: "Leyenda del gym", detail: "100 entrenos", kind: "sessions", target: 100 },
  { id: "v10", title: "Dos elefantes", detail: "10.000 kg movidos: lo que pesan los dos", kind: "volume", target: 10_000 },
  { id: "v50", title: "Levantaste un avión", detail: "50.000 kg movidos: uno de pasajeros, vacío", kind: "volume", target: 50_000 },
  { id: "v100", title: "Una ballena azul", detail: "100.000 kg movidos, y es el animal más grande", kind: "volume", target: 100_000 },
  { id: "v420", title: "La Estación Espacial", detail: "420.000 kg movidos: la has puesto en órbita tú", kind: "volume", target: 420_000 },
  { id: "r4", title: "Un mes sin fallar", detail: "4 semanas de racha", kind: "streak", target: 4 },
  { id: "r12", title: "No hay quien te pare", detail: "12 semanas de racha", kind: "streak", target: 12 },
  { id: "r26", title: "Medio año a fuego", detail: "26 semanas de racha", kind: "streak", target: 26 },
  { id: "r52", title: "Un año entero", detail: "52 semanas de racha", kind: "streak", target: 52 },
  { id: "l2", title: "De oro", detail: "Un ejercicio en nivel Oro", kind: "level", target: 2 },
  { id: "l4", title: "Diamante en bruto", detail: "Un ejercicio en nivel Diamante", kind: "level", target: 4 },
  { id: "f_lunes", title: "Enemigo de los lunes", detail: "Entrena 8 lunes", kind: "feat", target: 8 },
  { id: "f_finde", title: "Finde completo", detail: "Sábado y domingo, los dos", kind: "feat", target: 1 },
  { id: "f_vuelta", title: "Nunca me fui", detail: "Vuelve después de dos semanas sin venir", kind: "feat", target: 1 },
  { id: "f_bestia", title: "Modo bestia", detail: "5.000 kg en un solo entreno", kind: "feat", target: 5000 },
  { id: "f_explora", title: "Lo pruebo todo", detail: "20 ejercicios distintos", kind: "feat", target: 20 },
  { id: "f_uvas", title: "Entre uva y uva", detail: "Entrena en Nochevieja o en Año Nuevo", kind: "feat", target: 1 },
];
/** Lo que pone la medalla de los que no se cuentan por entrenos, kilos ni semanas. */
const FEAT_BADGES: Record<string, string> = { f_lunes: "Lunes", f_finde: "S + D", f_vuelta: "Volví", f_bestia: "5 t", f_explora: "20", f_uvas: "Uvas" };

/** Todo lo que miden los logros, de tus días de entreno. `bestLevel`, el mejor nivel de tus ejercicios. */
export function habitStats(entries: { exercise: string; day: string; volumeKg: number }[], bestLevel: number): HabitStats {
  const perDay = new Map<string, number>();
  for (const e of entries) perDay.set(e.day, (perDay.get(e.day) ?? 0) + e.volumeKg);
  const days = [...perDay.keys()].sort(), dates = days.map(parse);
  return {
    sessions: days.length, volumeKg: entries.reduce((sum, e) => sum + e.volumeKg, 0), longestStreak: longestStreak(days), bestLevel,
    feats: {
      f_lunes: dates.filter((date) => date.getDay() === 1).length,
      f_finde: dates.filter((date) => date.getDay() === 6 && perDay.has(toYmd(addDays(1, date)))).length,
      // Dos semanas o más entre un entreno y el siguiente.
      f_vuelta: days.filter((day, i) => i > 0 && day >= toYmd(addDays(14, dates[i - 1]))).length,
      f_bestia: Math.max(0, ...perDay.values()),
      f_explora: new Set(entries.map((e) => e.exercise)).size,
      f_uvas: days.filter((day) => day.endsWith("-12-31") || day.endsWith("-01-01")).length,
    },
  };
}

export const achievementValue = (a: HabitAchievement, stats: HabitStats): number => ({
  sessions: stats.sessions, volume: stats.volumeKg, streak: stats.longestStreak, level: Math.max(stats.bestLevel, 0), feat: stats.feats?.[a.id] ?? 0,
})[a.kind];
export const unlockedAchievements = (stats: HabitStats) => ACHIEVEMENTS.filter((a) => achievementValue(a, stats) >= a.target);

/** Lo que pone la medalla: «10», «50 t», «Oro». */
export const achievementBadge = (a: HabitAchievement) =>
  a.badge ?? FEAT_BADGES[a.id] ?? (a.kind === "volume" ? `${a.target / 1000} t` : a.kind === "level" ? LEVELS[a.target].name : String(a.target));

/** Un ejercicio en un día de entreno: lo mínimo que necesitan el resumen, los niveles y los logros. */
export interface HabitEntry { exercise: string; day: string; volumeKg: number; best1Rm: number | null }
export interface WeeklyRecap {
  monday: string;
  sessions: number;
  volumeKg: number;
  previousVolumeKg: number;
  /** Ejercicios que esa semana superaron su mejor 1RM estimado anterior. */
  records: string[];
  /** Ejercicios hechos esa semana, por número de días. */
  exercises: string[];
}

const best = (entries: HabitEntry[]) => Math.max(0, ...entries.map((e) => e.best1Rm ?? 0));
const kilos = (entries: HabitEntry[]) => entries.reduce((sum, e) => sum + e.volumeKg, 0);

/** El domingo, la semana que acaba; el resto de días, la anterior. Sin entrenos esa semana, nada. */
export function weeklyRecap(entries: HabitEntry[], now: Date = new Date()): WeeklyRecap | null {
  const current = mondayOf(now);
  const start = now.getDay() === 0 ? current : addDays(-7, current);
  const from = toYmd(start);
  const to = toYmd(addDays(7, start));
  const before = toYmd(addDays(-7, start));
  const week = entries.filter((e) => e.day >= from && e.day < to);
  if (!week.length) return null;
  const count = new Map<string, number>();
  week.forEach((e) => count.set(e.exercise, (count.get(e.exercise) ?? 0) + 1));
  const byName = (a: string, b: string) => (a < b ? -1 : a > b ? 1 : 0);
  return {
    monday: from,
    sessions: new Set(week.map((e) => e.day)).size,
    volumeKg: kilos(week),
    previousVolumeKg: kilos(entries.filter((e) => e.day >= before && e.day < from)),
    records: [...count.keys()].sort(byName).filter((name) => {
      const earlier = best(entries.filter((e) => e.exercise === name && e.day < from));
      return earlier > 0 && best(week.filter((e) => e.exercise === name)) > earlier;
    }),
    exercises: [...count].sort((a, b) => b[1] - a[1] || byName(a[0], b[0])).map(([name]) => name),
  };
}

const MILESTONES = [1, 2, 4, 8, 12, 16, 26, 52];
/** El camino de la racha: el hito que ya tienes, el próximo y los que vienen (hasta cuatro). `StreakInfo.path` en la app: cambia los dos a la vez. */
export function streakPath(weeks: number): { got: number; next: number; stops: number[]; progress: number } {
  const all = [...MILESTONES];
  while (all[all.length - 1] <= weeks || all.filter((stop) => stop > weeks).length < 3) all.push(all[all.length - 1] + 26);
  const ahead = all.filter((stop) => stop > weeks), got = all.filter((stop) => stop <= weeks).pop() ?? 0;
  return { got, next: ahead[0], stops: [...(got ? [got] : []), ...ahead].slice(0, 4), progress: (weeks - got) / (ahead[0] - got) };
}
