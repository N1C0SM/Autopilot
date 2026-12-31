/**
 * Lo que tiene que cumplir una rutina para publicarse en la Comunidad: nombres que digan algo y ejercicios que
 * encajen con ellos (`PublishRules` en la app; mismos textos y mismas reglas, cambiar las dos a la vez).
 */
interface Exercise { name: string; series?: number | string; muscle_group?: string | null }
interface Session { day_title?: string | null; exercises?: Exercise[] }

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
export function publishProblems(name: string, sessions: readonly Session[]): string[] {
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
    if (exercises.some((exercise) => Number(exercise.series) < 1 || Number(exercise.series) > 10)) out.push(`En «${label}», entre 1 y 10 series por ejercicio.`);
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
