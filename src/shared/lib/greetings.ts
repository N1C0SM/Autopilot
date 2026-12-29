/** El título de cada pestaña y una línea con el dato que importa: sin saludos ni exclamaciones. Igual que `Greeting` en `Habit.swift`: cambia las dos a la vez. */
export interface Greeting { title: string; detail: string }

export type HomeMoment = "starter" | "empty" | "start" | "resume" | "done" | "week";

/** «nico pérez» → «Nico». */
export const callName = (name?: string | null) => {
  const first = (name ?? "").trim().split(/\s+/)[0] ?? "";
  return first && !first.includes("@") ? first[0].toUpperCase() + first.slice(1) : "";
};

export function homeGreeting(moment: HomeMoment, now: Date = new Date(), setsLeft = 0): Greeting {
  const date = now.toLocaleDateString("es-ES", { weekday: "long", day: "numeric", month: "long" });
  const day = date[0].toUpperCase() + date.slice(1);
  return { title: "Hoy", detail: moment === "resume" && setsLeft > 0 ? `Entreno a medias · ${setsLeft === 1 ? "queda 1 serie" : `quedan ${setsLeft} series`}` : day };
}

export function screenGreeting(screen: "training" | "progress" | "nutrition" | "settings", streak = 0): Greeting {
  switch (screen) {
    case "training": return { title: "Entreno", detail: "Tus rutinas y las de la comunidad" };
    case "nutrition": return { title: "Nutrición", detail: "Calorías, macros y comidas" };
    case "settings": return { title: "Ajustes", detail: "Tu cuenta y tu forma de entrenar" };
    default: return { title: "Progreso", detail: streak > 1 ? `${streak} semanas seguidas entrenando` : "Fuerza, físico y récords" };
  }
}

/** Lo que Plus haría justo ahora, en una fila de Hoy: ayuda con lo que acabas de hacer, no un anuncio (`plusStep` en la app). */
export function plusStep(moment: HomeMoment): Greeting {
  if (moment === "done") return { title: "Peso para la próxima sesión", detail: "Plus lo calcula con lo que has levantado." };
  if (moment === "week") return { title: "Progresión de cargas", detail: "Plus te dice cuánto peso añadir." };
  return { title: "Comidas del día", detail: "Plus las prepara con lo que te gusta." };
}
