/**
 * Lo que tiene que cumplir una rutina para estar en la Comunidad, sea de Autopilot o de cualquiera: los límites de
 * Admin → Reglas, nombres que digan algo y ejercicios que encajen con ellos (`PublishRules` en la app; mismos textos y mismas reglas, cambiar las dos a la vez).
 */
interface Exercise { name: string; series?: number | string; reps?: string | number | null; rest?: string | number | null; muscle_group?: string | null }
interface Session { day_title?: string | null; exercises?: Exercise[] }

/** Los límites de Admin → Reglas que se pueden medir en una rutina (`RoutineLimits` en la app). */
export interface RoutineLimits { sets: [number, number]; series: [number, number]; reps: [number, number]; rest: [number, number] }
type RulesRow = Record<string, unknown>;
const digits = (value: unknown) => (String(value ?? "").match(/\d+/g) ?? []).map(Number);
const span = (values: number[]): [number, number] => [Math.min(...values), Math.max(...values)];
/** Segundos de «90s» o «2 min»; null si no se entiende. */
export const restSeconds = (value: unknown): number | null => {
  const n = digits(value);
  return n.length === 1 ? n[0] * (/min/i.test(String(value)) ? 60 : 1) : null;
};
export function routineLimits(row: RulesRow = {}): RoutineLimits {
  const num = (key: string, base: number) => (Number(row[key]) > 0 ? Number(row[key]) : base);
  const reps = span([row.reps_fuerza ?? "4-8", row.reps_hipertrofia ?? "8-15", row.reps_resistencia ?? "15-25"].flatMap(digits));
  const rest = span([row.rest_fuerza ?? "180s", row.rest_hipertrofia ?? "90s", row.rest_resistencia ?? "45s"].map(restSeconds).filter((n): n is number => n !== null));
  return {
    sets: [num("min_sets_per_session", 12), num("max_sets_per_session", 20)],
    series: [Math.min(num("series_p1_min", 3), num("series_p2_min", 3), num("series_p3_min", 2)), Math.max(num("series_p1_max", 5), num("series_p2_max", 4), num("series_p3_max", 3))],
    reps, rest,
  };
}
export const limitsLine = ({ sets, series, reps, rest }: RoutineLimits) =>
  `De ${sets[0]} a ${sets[1]} series por sesión, de ${series[0]} a ${series[1]} por ejercicio, de ${reps[0]} a ${reps[1]} repeticiones y de ${rest[0]} a ${rest[1]} s de descanso.`;

function overLimits(label: string, exercises: Exercise[], limits: RoutineLimits): string[] {
  const out: string[] = [], total = exercises.reduce((sum, exercise) => sum + (Number(exercise.series) || 0), 0);
  const outside = (values: number[], [min, max]: [number, number]) => values.some((value) => value < min || value > max);
  const who = (list: Exercise[]) => list.map((exercise) => exercise.name).join(", ");
  if (outside([total], limits.sets)) out.push(`«${label}» suma ${total} series: entre ${limits.sets[0]} y ${limits.sets[1]} por sesión.`);
  const series = exercises.filter((exercise) => outside([Number(exercise.series) || 0], limits.series));
  if (series.length) out.push(`En «${label}», entre ${limits.series[0]} y ${limits.series[1]} series por ejercicio: ${who(series)}.`);
  // Lo que va por tiempo («30s») o «al fallo» no se mide en repeticiones.
  const reps = exercises.filter((exercise) => !/[a-z]/i.test(String(exercise.reps ?? "")) && outside(digits(exercise.reps), limits.reps));
  if (reps.length) out.push(`En «${label}», entre ${limits.reps[0]} y ${limits.reps[1]} repeticiones: ${who(reps)}.`);
  const rest = exercises.filter((exercise) => { const s = restSeconds(exercise.rest); return s !== null && outside([s], limits.rest); });
  if (rest.length) out.push(`En «${label}», entre ${limits.rest[0]} y ${limits.rest[1]} s de descanso: ${who(rest)}.`);
  return out;
}

const plain = (text: string) => text.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().trim();
const ACRONYMS = ["ppl", "ul", "fb", "hiit", "hit", "wod", "emom", "amrap", "gvt", "rpe"];
const EMPTY = ["hola", "test", "prueba", "pruebas", "rutina", "mi rutina", "nueva rutina", "sin nombre", "sesion", "entreno", "ejercicio", "dia", "nombre", "xd", "jaja", "nada", "ojo"];
const ARMS = ["bicep", "tricep", "antebrazo"], LEGS = ["cuadricep", "isquio", "femoral", "gluteo", "gemelo", "aductor", "abductor", "pierna", "soleo"], BACK = ["espalda", "dorsal", "trapecio", "lumbar"];
/** Lo que promete cada palabra, los músculos que lo cumplen y los que suelen acompañarlos. */
const FOCUS: [string, string[], string[], string[]?][] = [
  ["empuje", ["push", "empuje"], ["pecho", "hombro", "tricep"]],
  ["tirón", ["pull", "tiron", "traccion"], [...BACK, "bicep", "antebrazo", "hombro"]],
  ["pierna", ["leg", "pierna", "lower", "inferior"], LEGS],
  ["torso", ["torso", "upper", "superior"], ["pecho", "hombro", ...BACK, ...ARMS]],
  ["pecho", ["pecho", "chest", "pectoral"], ["pecho"], ["hombro", "tricep"]],
  ["espalda", ["espalda", "back"], BACK, ["bicep", "antebrazo", "hombro"]],
  ["hombro", ["hombro", "shoulder", "deltoide"], ["hombro"], ["trapecio", "pecho", "tricep"]],
  ["brazo", ["brazo", "arms"], ARMS],
  ["bíceps", ["bicep"], ["bicep"], ARMS],
  ["tríceps", ["tricep"], ["tricep"], ARMS],
  ["glúteo", ["gluteo", "glute"], ["gluteo"], LEGS],
  ["core", ["core", "abdom", "abs"], ["core", "abdom", "oblicuo"]],
];

/** No dice nada: «asdf», «ccc», «hola», «.». */
export function isEmptyName(raw: string): boolean {
  const text = plain(raw).replace(/\s*\(copia\)$/, "");
  if (ACRONYMS.includes(text)) return false;
  const letters = text.replace(/[^a-zñ]/g, "");
  return letters.length < 3 || EMPTY.includes(text) || /(\S)\1\1/.test(text.replace(/[\d.]/g, "")) || !/[aeiouy]/.test(letters) || /^(asd|qwe|zxc|jkl|dfg)/.test(letters);
}

function mismatch(title: string, exercises: Exercise[]): string | null {
  const words = plain(title), groups = exercises.map((exercise) => plain(exercise.muscle_group ?? "")).filter(Boolean);
  const promised = FOCUS.filter(([, keys]) => keys.some((key) => words.includes(key)));
  if (!promised.length || !groups.length) return null;
  const fits = (group: string, muscles: string[]) => muscles.some((muscle) => group.includes(muscle));
  for (const [label, , muscles] of promised) if (!groups.some((group) => fits(group, muscles))) return `«${title.trim()}» no tiene ningún ejercicio de ${label}.`;
  // El abdomen acompaña a cualquier sesión: no cuenta en contra.
  const rest = groups.filter((group) => !fits(group, ["core", "abdom", "oblicuo"]));
  const inside = rest.filter((group) => promised.some(([, , muscles, near = []]) => fits(group, [...muscles, ...near]))).length;
  return rest.length && inside * 2 < rest.length ? `«${title.trim()}» no encaja: la mayoría de sus ejercicios trabajan otra cosa.` : null;
}

/** Lo que falta para poder publicarla, dicho para arreglarlo; vacío si está lista. */
export function publishProblems(name: string, sessions: readonly Session[], limits: RoutineLimits = routineLimits()): string[] {
  const out: string[] = [];
  if (isEmptyName(name)) out.push("Ponle un nombre que diga qué es, como «Torso y pierna» o «Push de fuerza».");
  else if (/\(copia\)/i.test(name)) out.push("Quita «(copia)» del nombre.");
  else if (/https?:|www\.|@/i.test(name)) out.push("El nombre no puede llevar enlaces.");
  sessions.forEach((session, index) => {
    const title = session.day_title?.trim() ?? "", exercises = session.exercises ?? [];
    const label = title || `Sesión ${index + 1}`;
    if (sessions.length > 1 && isEmptyName(title)) out.push(`Pon a la sesión ${index + 1} un nombre que diga qué se trabaja.`);
    if (exercises.length < 3) out.push(`«${label}» necesita al menos 3 ejercicios.`);
    const names = exercises.map((exercise) => plain(exercise.name)), twice = exercises.find((exercise, i) => names.indexOf(plain(exercise.name)) !== i);
    if (twice) out.push(`«${label}» repite ${twice.name}.`);
    out.push(...overLimits(label, exercises, limits));
    const wrong = title ? mismatch(title, exercises) : null;
    if (wrong) out.push(wrong);
  });
  const whole = isEmptyName(name) ? null : mismatch(name, sessions.flatMap((session) => session.exercises ?? []));
  if (whole && !out.includes(whole)) out.push(whole);
  return out;
}

/** Motivos de siempre, para no escribirlos cada vez. */
export const REVIEW_REASONS = [
  "El nombre no dice qué se entrena.",
  "Los ejercicios no encajan con el nombre.",
  "Le faltan ejercicios para ser una sesión completa.",
  "Ya hay una muy parecida en la Comunidad.",
];
