import { groupedInt } from "@/shared/lib/workoutSummaryFormat";

/**
 * Macros de cada comida del día, cuadrados con el objetivo: la proteína, los carbos, las
 * grasas y las kcal de todas las comidas suman exactamente lo que marca el resumen.
 *
 * Si la IA dio los gramos de cada comida, se reparten en esa proporción; si no (comidas
 * antiguas o de respaldo), según el tipo de comida (`mealShare`). La app nativa
 * replica este cálculo en `NutritionView` (OtherViews.swift): mismas cifras en todas partes.
 */

/** Ingrediente con su peso, para pesarlo en báscula. */
export interface PlanIngredient {
  food?: string;
  grams?: number;
  unit?: string;
}

export interface PlanMeal {
  name: string;
  description: string;
  ingredients?: PlanIngredient[];
  protein?: number;
  carbs?: number;
  fats?: number;
}

export interface MealMacros {
  kcal: number;
  protein: number;
  carbs: number;
  fats: number;
}

/** Reparte `total` (redondeado) en enteros proporcionales a `weights` que suman exactamente `total`. */
export function splitExact(total: number, weights: number[]): number[] {
  if (!weights.length) return [];
  const target = Math.max(0, Math.round(total));
  const sum = weights.reduce((s, w) => s + w, 0);
  const ws = sum > 0 ? weights : weights.map(() => 1);
  const wsum = sum > 0 ? sum : ws.length;
  const raw = ws.map((w) => (target * w) / wsum);
  const out = raw.map((r) => Math.floor(r));
  let rest = target - out.reduce((s, n) => s + n, 0);
  // Mayor resto primero; a igualdad, la comida anterior.
  const order = raw.map((r, i) => ({ frac: r - Math.floor(r), i })).sort((a, b) => b.frac - a.frac || a.i - b.i);
  for (let k = 0; rest > 0; k++, rest--) out[order[k % order.length].i] += 1;
  return out;
}

/**
 * Peso de cada comida en el día cuando la IA no dio sus gramos: desayuno, comida y cena llevan más
 * que los tentempiés (antes todas pesaban igual y salían idénticas, p. ej. 372 kcal cada una).
 */
export function mealShare(name: string): number {
  const n = name.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
  if (/media manana|merienda|snack|tentempie|picoteo|recena|pre.?entreno|post.?entreno|batido/.test(n)) return 1;
  if (/almuerzo|comida/.test(n)) return 3;
  if (/desayuno|cena/.test(n)) return 2.5;
  return 1.5;
}

const weightsOf = (meals: PlanMeal[], key: "protein" | "carbs" | "fats") => {
  const own = meals.every((m) => typeof m[key] === "number" && Number.isFinite(m[key]) && (m[key] as number) >= 0);
  return meals.map((m) => (own ? (m[key] as number) : mealShare(m.name)));
};

export function mealMacros(meals: PlanMeal[], target: MealMacros): MealMacros[] {
  const protein = splitExact(target.protein, weightsOf(meals, "protein"));
  const carbs = splitExact(target.carbs, weightsOf(meals, "carbs"));
  const fats = splitExact(target.fats, weightsOf(meals, "fats"));
  const kcal = splitExact(target.kcal, meals.map((_, i) => protein[i] * 4 + carbs[i] * 4 + fats[i] * 9));
  return meals.map((_, i) => ({ kcal: kcal[i], protein: protein[i], carbs: carbs[i], fats: fats[i] }));
}

/** Ingredientes válidos de la comida, con su cantidad lista para pintar («80 g», «200 ml»). */
export function mealIngredients(meal: PlanMeal): { food: string; amount: string }[] {
  return (Array.isArray(meal.ingredients) ? meal.ingredients : [])
    .filter((i) => typeof i?.food === "string" && i.food.trim() && typeof i.grams === "number" && i.grams > 0)
    .map((i) => ({ food: (i.food as string).trim(), amount: `${Math.round(i.grams as number)} ${i.unit === "ml" ? "ml" : "g"}` }));
}

/**
 * Línea tranquila de cada comida en «Comidas de hoy», detrás de sus kcal: «P 40 g · H 62 g · G 14 g»
 * (proteína, hidratos, grasas). La app la escribe igual (`NutritionView.macroDetail`).
 */
export function mealMacroDetail(m: MealMacros): string {
  return `P ${m.protein} g · H ${m.carbs} g · G ${m.fats} g`;
}

/** Lo mismo, dicho para VoiceOver: «640 kcal: 40 g de proteína, 62 g de hidratos y 14 g de grasas». */
export function mealMacroLabel(m: MealMacros): string {
  return `${groupedInt(m.kcal)} kcal: ${m.protein} g de proteína, ${m.carbs} g de hidratos y ${m.fats} g de grasas`;
}

/** Suma de las comidas marcadas: marcarlas todas da exactamente el objetivo. */
export function sumMacros(list: MealMacros[]): MealMacros {
  return list.reduce(
    (s, m) => ({ kcal: s.kcal + m.kcal, protein: s.protein + m.protein, carbs: s.carbs + m.carbs, fats: s.fats + m.fats }),
    { kcal: 0, protein: 0, carbs: 0, fats: 0 },
  );
}
