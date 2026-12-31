/** Hasta qué hora toca cada comida; sin nombre conocido, el día repartido entre las que haya. */
const UNTIL: Record<string, number> = { desayuno: 11, "media manana": 13, almuerzo: 16, comida: 17, merienda: 20, cena: 24 };
const plain = (name: string) => name.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").trim();

/**
 * La comida que toca ahora: la primera sin marcar a la que no se le ha pasado la hora. Si ya no queda ninguna, nada.
 * Es `DayMeal.next` en la app y los widgets: cambia los dos a la vez.
 */
export function nextMeal<T extends { name: string }>(meals: readonly T[], done: ReadonlySet<string>, hour = new Date().getHours()): T | null {
  return meals.find((meal, i) => !done.has(meal.name) && (UNTIL[plain(meal.name)] ?? (24 * (i + 1)) / meals.length) > hour) ?? null;
}
