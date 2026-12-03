/**
 * Kcal del día: las guardadas, salvo que no cuadren con los macros (más de un 10 % de diferencia);
 * entonces mandan los macros, para que Inicio, Nutrición y el anillo digan siempre la misma cifra
 * (como `NutritionMath.kcal` en la app).
 */
export function dayKcal(calories: unknown, protein: number, carbs: number, fats: number): number {
  const stored = Number(calories) || 0;
  const energy = protein * 4 + carbs * 4 + fats * 9;
  if (energy <= 0) return stored;
  if (stored <= 0 || Math.abs(stored - energy) > energy * 0.1) return Math.round(energy);
  return stored;
}
