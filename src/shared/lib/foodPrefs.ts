/**
 * Qué te gusta comer, en una sola lista (primera vez con Plus y Ajustes): lo que no está, no te gusta y
 * no sale en tus comidas. Se guarda en los campos de siempre: los gustos como segmento «Le gusta: …» de
 * `onboarding.nutrition_preferences` y las alergias en `onboarding.allergies` (lista con comas).
 * `ai-generate-meals` lee los dos. Igual que `FoodPrefs` en la app.
 */
import { realAllergies } from "../../../supabase/functions/_shared/nutrition";

/** Cuánto le gusta cocinar (preferencias de comidas de Plus). */
export const COOKING = [
  { v: "quick", l: "Rápido, sin complicarme", d: "Recetas de menos de 15 min" },
  { v: "normal", l: "Algo de cocina", d: "Platos sencillos y variados" },
  { v: "loves", l: "Me gusta cocinar", d: "Recetas más elaboradas" },
] as const;

export const FOOD_LIKES = [
  "Pollo", "Pavo", "Ternera", "Cerdo", "Pescado", "Atún", "Marisco", "Huevos", "Arroz", "Pasta", "Patata", "Pan",
  "Avena", "Legumbres", "Verduras", "Fruta", "Yogur", "Queso", "Leche", "Frutos secos", "Tofu",
] as const;

/** Con menos no sale un día de comidas: se piden al menos tres. */
export const MIN_LIKES = 3;

/** Textos que la app repite tal cual (`FoodPrefs`). */
export const FOOD_COPY = {
  likesNote: "Solo usaremos lo que elijas. Lo que no esté, no saldrá.",
  likesPlaceholder: "Añade otra comida",
  allergiesPlaceholder: "Añade una alergia",
  minimum: "Elige al menos 3 comidas",
} as const;

const LIKES_PREFIX = "Le gusta: ";
/** Lo que no es un gusto: cuántas comidas y cuánto cocina. «Evitar: …» es antiguo y ya está en alergias. */
const isMeta = (segment: string) => /^\d+ comidas al día$/.test(segment) || segment.startsWith("Cocina: ");
const segments = (prefs: string) => prefs.split(" · ").map((s) => s.trim()).filter(Boolean);

/** Comidas al día que se pueden elegir y la que eligió (`FoodPrefs.readCount` en la app). */
export const MEAL_COUNTS = [2, 3, 4, 5] as const;
export const readCount = (prefs: string): number | null => Number(/(?:^| · )(\d+) comidas al día/.exec(prefs)?.[1]) || null;
export const writeCount = (prefs: string, n: number): string =>
  [`${n} comidas al día`, ...segments(prefs).filter((s) => !s.endsWith(" comidas al día"))].join(" · ");

export const splitList = (text: string): string[] =>
  text.split(/[,;\n]/).map((s) => s.trim()).filter(Boolean);

const fold = (s: string) => s.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();

export const toggleInList = (list: string[], item: string): string[] =>
  list.some((x) => fold(x) === fold(item)) ? list.filter((x) => fold(x) !== fold(item)) : [...list, item];

/** Lo escrito a mano pasa a ser chips: «arroz, salmon» → Arroz (el de la lista) y Salmon, sin repetidos. */
export const addToList = (list: string[], text: string, options: readonly string[] = []): string[] => {
  const out = [...list];
  for (const raw of splitList(text.replace(/·/g, ","))) {
    const word = raw.replace(/\s+/g, " ").slice(0, 40);
    const item = options.find((o) => fold(o) === fold(word)) ?? word.charAt(0).toUpperCase() + word.slice(1);
    if (!out.some((x) => fold(x) === fold(item))) out.push(item);
  }
  return out;
};

/** Gustos guardados. Lo que se escribió a mano en el antiguo cuadro de preferencias también sale como chip. */
export const readLikes = (prefs: string): string[] =>
  segments(prefs)
    .filter((s) => !isMeta(s) && !s.startsWith("Evitar: "))
    .reduce<string[]>((list, s) => addToList(list, s.startsWith(LIKES_PREFIX) ? s.slice(LIKES_PREFIX.length) : s, FOOD_LIKES), []);

/** Solo alergias: con gustos elegidos, los antiguos «Vegano» o «Picante» de «no comes» no cuentan. */
export const readAllergies = (allergies: string, prefs: string): string[] => splitList(realAllergies(allergies, prefs));

export const writeLikes = (prefs: string, likes: string[]): string =>
  [...segments(prefs).filter(isMeta), likes.length ? `${LIKES_PREFIX}${likes.join(", ")}` : ""].filter(Boolean).join(" · ");
