import type { DayPlan } from "@/shared/types/training";
import { figureSlug } from "@/shared/lib/bundledFigure";
import type { LightMediaMap } from "@/shared/lib/exerciseLightMedia";

/**
 * Programas de la comunidad: los mismos que `TrainingRepo.builtinTemplates` en la app (Core/Training.swift). Todos sus
 * ejercicios tienen animación propia (`bundledFigure.ts`); lo comprueba `communityRoutines.test.ts`.
 */
export type CommunityRoutine = { id: string; name: string; description: string | null; days: DayPlan[] };

/** Ejercicios que aún no tienen animación (figura propia o la subida en Admin → Ejercicios): con alguno no se publica. */
export const withoutAnimation = (days: readonly DayPlan[], media?: LightMediaMap): string[] =>
  [...new Set(days.flatMap((day) => (day.exercises ?? []).map((exercise) => exercise.name)))]
    .filter((name) => !figureSlug(name) && ![media?.plain, media?.dark, media?.light].some((map) => map?.[name]?.loop));

type Row = [name: string, group: string, series: number, reps: string, rest: string];
const idOf = (name: string) => name.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().split(/[^a-z0-9]+/).filter(Boolean).join("-");
const routine = (id: string, name: string, description: string, days: [day: string, title: string, focus: string, rows: Row[]][]): CommunityRoutine => ({
  id, name, description,
  days: days.map(([day, title, focus, rows]) => ({
    day, type: "gimnasio", routine_name: name, day_title: title, muscle_focus: focus, custom: true,
    exercises: rows.map(([exercise, group, series, reps, rest]) => ({ exercise_id: idOf(exercise), name: exercise, series, reps, weight: "0", rest, muscle_group: group })),
  }) as unknown as DayPlan),
});

const push: Row[] = [
  ["Press banca", "Pecho", 4, "6-8", "120s"],
  ["Press inclinado con mancuernas", "Pecho", 3, "8-10", "90s"],
  ["Elevación lateral con mancuernas", "Hombros", 3, "10-12", "60s"],
  ["Elevación lateral unilateral en polea", "Hombros", 3, "12-15", "60s"],
  ["Aperturas en polea", "Pecho", 3, "12-15", "60s"],
  ["Extensión de tríceps en polea", "Tríceps", 3, "10-12", "60s"],
  ["Extensión de tríceps por encima de la cabeza", "Tríceps", 3, "10-12", "60s"],
];
const pull: Row[] = [
  ["Jalón al pecho", "Espalda", 4, "8-10", "120s"],
  ["Remo en máquina", "Espalda", 3, "8-10", "90s"],
  ["Remo unilateral en polea", "Espalda", 3, "10-12", "90s"],
  ["Pullover en polea", "Espalda", 3, "12-15", "60s"],
  ["Pájaros en máquina", "Hombros", 3, "12-15", "60s"],
  ["Curl de bíceps en polea", "Bíceps", 3, "10-12", "60s"],
  ["Curl martillo", "Bíceps", 3, "10-12", "60s"],
];
const legs: Row[] = [
  ["Prensa", "Piernas", 4, "6-8", "180s"],
  ["Hip thrust", "Glúteos", 3, "8-10", "120s"],
  ["Peso muerto rumano con mancuernas", "Piernas", 3, "8-10", "120s"],
  ["Extensión de cuádriceps", "Piernas", 3, "12-15", "60s"],
  ["Curl femoral sentado", "Piernas", 3, "10-12", "60s"],
  ["Gemelos en máquina", "Piernas", 4, "12-15", "60s"],
];
const upperA: Row[] = [
  ["Press banca", "Pecho", 4, "6-8", "120s"],
  ["Jalón al pecho", "Espalda", 4, "8-10", "120s"],
  ["Press inclinado con mancuernas", "Pecho", 3, "8-10", "90s"],
  ["Remo unilateral en polea", "Espalda", 3, "10-12", "90s"],
  ["Elevación lateral unilateral en polea", "Hombros", 3, "12-15", "60s"],
  ["Curl de bíceps en polea", "Bíceps", 2, "10-12", "60s"],
  ["Extensión de tríceps en polea", "Tríceps", 2, "10-12", "60s"],
];
const lowerA: Row[] = [
  ["Prensa", "Piernas", 4, "6-8", "180s"],
  ["Peso muerto rumano con mancuernas", "Piernas", 3, "8-10", "120s"],
  ["Extensión de cuádriceps", "Piernas", 3, "12-15", "60s"],
  ["Curl femoral sentado", "Piernas", 3, "10-12", "60s"],
  ["Gemelos en máquina", "Piernas", 4, "12-15", "60s"],
];
const upperB: Row[] = [
  ["Press de pecho en máquina", "Pecho", 4, "8-10", "90s"],
  ["Remo en máquina", "Espalda", 4, "8-10", "90s"],
  ["Press inclinado en máquina", "Pecho", 3, "10-12", "90s"],
  ["Pullover en polea", "Espalda", 3, "12-15", "60s"],
  ["Pájaros en polea", "Hombros", 3, "12-15", "60s"],
  ["Curl martillo", "Bíceps", 3, "10-12", "60s"],
  ["Extensión de tríceps por encima de la cabeza", "Tríceps", 3, "10-12", "60s"],
];
const lowerB: Row[] = [
  ["Hip thrust", "Glúteos", 4, "8-10", "120s"],
  ["Prensa", "Piernas", 3, "12", "120s"],
  ["Extensión de cuádriceps", "Piernas", 3, "12-15", "60s"],
  ["Curl femoral tumbado", "Piernas", 3, "10-12", "60s"],
  ["Abductores en máquina", "Glúteos", 3, "15", "60s"],
  ["Gemelos en máquina", "Piernas", 4, "15", "60s"],
];

export const COMMUNITY_ROUTINES: CommunityRoutine[] = [
  routine("a0000001-0000-4000-8000-000000000001", "Full Body 3 días", "Para empezar o con poco tiempo: todo el cuerpo, 3 días por semana.", [
    ["Lunes", "Full Body A", "Cuerpo completo", [
      ["Prensa", "Piernas", 4, "6-8", "180s"],
      ["Press banca", "Pecho", 4, "6-8", "120s"],
      ["Jalón al pecho", "Espalda", 3, "8-12", "90s"],
      ["Elevación lateral con mancuernas", "Hombros", 3, "10-12", "60s"],
      ["Curl femoral sentado", "Piernas", 3, "10-12", "60s"],
      ["Crunch en polea", "Core", 3, "12-15", "60s"],
    ]],
    ["Miércoles", "Full Body B", "Cuerpo completo", [
      ["Peso muerto rumano con mancuernas", "Piernas", 4, "8-10", "120s"],
      ["Press inclinado con mancuernas", "Pecho", 4, "8-10", "90s"],
      ["Remo en máquina", "Espalda", 3, "8-12", "90s"],
      ["Prensa", "Piernas", 3, "10-12", "120s"],
      ["Elevación lateral unilateral en polea", "Hombros", 3, "12-15", "60s"],
      ["Curl de bíceps en polea", "Bíceps", 3, "10-12", "60s"],
    ]],
    ["Viernes", "Full Body C", "Cuerpo completo", [
      ["Hip thrust", "Glúteos", 4, "8-10", "120s"],
      ["Press de pecho en máquina", "Pecho", 3, "8-12", "90s"],
      ["Remo unilateral en polea", "Espalda", 3, "10-12", "90s"],
      ["Extensión de cuádriceps", "Piernas", 3, "12-15", "60s"],
      ["Extensión de tríceps en polea", "Tríceps", 3, "10-12", "60s"],
      ["Elevaciones de piernas", "Core", 3, "12", "60s"],
    ]],
  ]),
  routine("a0000001-0000-4000-8000-000000000002", "Push Pull Legs", "El clásico de 3 días: empuje, tirón y pierna.", [
    ["Lunes", "Push", "Pecho, hombros y tríceps", push],
    ["Miércoles", "Pull", "Espalda y bíceps", pull],
    ["Viernes", "Legs", "Piernas", legs],
  ]),
  routine("a0000001-0000-4000-8000-000000000003", "PPL ×2 (6 días)", "Push Pull Legs dos veces por semana: máximo volumen para ganar músculo.", [
    ["Lunes", "Push", "Pecho, hombros y tríceps", push],
    ["Martes", "Pull", "Espalda y bíceps", pull],
    ["Miércoles", "Legs", "Piernas", legs],
    ["Jueves", "Push", "Pecho, hombros y tríceps", push],
    ["Viernes", "Pull", "Espalda y bíceps", pull],
    ["Sábado", "Legs", "Piernas", legs],
  ]),
  routine("a0000001-0000-4000-8000-000000000004", "Upper / Lower (4 días)", "Torso y pierna alternos: cada músculo dos veces por semana.", [
    ["Lunes", "Upper A", "Tren superior", upperA],
    ["Martes", "Lower A", "Tren inferior", lowerA],
    ["Jueves", "Upper B", "Tren superior", upperB],
    ["Viernes", "Lower B", "Tren inferior", lowerB],
  ]),
  routine("a0000001-0000-4000-8000-000000000005", "PPL + Upper/Lower (5 días)", "Lo mejor de los dos: torso y pierna, y después Push Pull Legs.", [
    ["Lunes", "Upper", "Tren superior", upperA],
    ["Martes", "Lower", "Tren inferior", lowerA],
    ["Jueves", "Push", "Pecho, hombros y tríceps", push],
    ["Viernes", "Pull", "Espalda y bíceps", pull],
    ["Sábado", "Legs", "Piernas", legs],
  ]),
  routine("a0000001-0000-4000-8000-000000000006", "Arnold Split (6 días)", "La rutina de Arnold: pecho y espalda, hombros y brazos, pierna. Dos vueltas por semana.", [
    ["Lunes", "Pecho y espalda", "Pecho y espalda", [
      ["Press banca", "Pecho", 4, "6-8", "120s"],
      ["Jalón al pecho", "Espalda", 4, "8-10", "120s"],
      ["Press inclinado con mancuernas", "Pecho", 3, "8-10", "90s"],
      ["Remo en máquina", "Espalda", 3, "8-10", "90s"],
      ["Aperturas en polea", "Pecho", 3, "12-15", "60s"],
      ["Pullover en polea", "Espalda", 3, "12-15", "60s"],
    ]],
    ["Martes", "Hombros y brazos", "Hombros, bíceps y tríceps", [
      ["Elevación lateral con mancuernas", "Hombros", 4, "10-12", "60s"],
      ["Elevación lateral unilateral en polea", "Hombros", 4, "12-15", "60s"],
      ["Pájaros en máquina", "Hombros", 3, "12-15", "60s"],
      ["Curl de bíceps en polea", "Bíceps", 3, "10-12", "60s"],
      ["Extensión de tríceps en polea", "Tríceps", 3, "10-12", "60s"],
      ["Curl martillo", "Bíceps", 3, "10-12", "60s"],
      ["Extensión de tríceps por encima de la cabeza", "Tríceps", 3, "10-12", "60s"],
    ]],
    ["Miércoles", "Pierna", "Piernas", legs],
    ["Jueves", "Pecho y espalda", "Pecho y espalda", [
      ["Press inclinado en máquina", "Pecho", 4, "8-10", "90s"],
      ["Remo unilateral en polea", "Espalda", 4, "8-10", "90s"],
      ["Press de pecho en máquina", "Pecho", 3, "10-12", "90s"],
      ["Jalón al pecho", "Espalda", 3, "10-12", "90s"],
      ["Pec deck", "Pecho", 3, "12-15", "60s"],
      ["Pullover en polea", "Espalda", 3, "12-15", "60s"],
    ]],
    ["Viernes", "Hombros y brazos", "Hombros, bíceps y tríceps", [
      ["Elevación lateral con mancuernas", "Hombros", 4, "10-12", "60s"],
      ["Elevación lateral unilateral en polea", "Hombros", 4, "12-15", "60s"],
      ["Pájaros en polea", "Hombros", 3, "12-15", "60s"],
      ["Curl martillo", "Bíceps", 3, "10-12", "60s"],
      ["Extensión de tríceps en polea", "Tríceps", 3, "10-12", "60s"],
      ["Curl de bíceps en polea", "Bíceps", 3, "12-15", "60s"],
    ]],
    ["Sábado", "Pierna", "Piernas", lowerB],
  ]),
  routine("a0000001-0000-4000-8000-000000000007", "Glúteos y piernas (3 días)", "Dos días de glúteo y pierna y uno de torso para un físico equilibrado.", [
    ["Lunes", "Glúteo A", "Glúteos y piernas", [
      ["Hip thrust", "Glúteos", 4, "8-10", "120s"],
      ["Patada de glúteo en máquina", "Glúteos", 3, "12-15", "60s"],
      ["Abductores en máquina", "Glúteos", 3, "15-20", "60s"],
      ["Peso muerto rumano con mancuernas", "Piernas", 3, "10", "120s"],
      ["Prensa", "Piernas", 3, "12", "120s"],
    ]],
    ["Miércoles", "Torso", "Tren superior", [
      ["Jalón al pecho", "Espalda", 3, "10-12", "90s"],
      ["Press de pecho en máquina", "Pecho", 3, "10-12", "90s"],
      ["Remo unilateral en polea", "Espalda", 3, "10-12", "90s"],
      ["Elevación lateral unilateral en polea", "Hombros", 3, "12-15", "60s"],
      ["Crunch en polea", "Core", 3, "12-15", "60s"],
    ]],
    ["Viernes", "Glúteo B", "Glúteos y piernas", [
      ["Prensa", "Piernas", 4, "8", "150s"],
      ["Hip thrust", "Glúteos", 3, "12", "90s"],
      ["Curl femoral sentado", "Piernas", 3, "12", "60s"],
      ["Aductores en máquina", "Piernas", 3, "15", "60s"],
      ["Gemelos en máquina", "Piernas", 3, "15", "60s"],
    ]],
  ]),
];
