/** La frase que recibe en cada pestaña, sin personajes. Igual que `Greeting` en `Habit.swift`: cambia las dos a la vez. */
export interface Greeting { title: string; detail: string }

export type HomeMoment = "starter" | "empty" | "start" | "resume" | "done" | "week";

/** «nico pérez» → «Nico». */
export const callName = (name?: string | null) => {
  const first = (name ?? "").trim().split(/\s+/)[0] ?? "";
  return first && !first.includes("@") ? first[0].toUpperCase() + first.slice(1) : "";
};

export function homeGreeting(moment: HomeMoment, name = "", minutes?: number | null, setsLeft = 0): Greeting {
  switch (moment) {
    case "starter": return { title: name ? `¡Ey, ${name}!` : "¡Ey!", detail: "Te preparo la rutina en un momento." };
    case "empty": return { title: "Nos falta una sesión", detail: "Añádela y empezamos." };
    case "resume": return { title: "¡No lo dejes a medias!", detail: setsLeft === 1 ? "Te queda 1 serie." : setsLeft > 1 ? `Te quedan ${setsLeft} series.` : "Ya casi lo tienes." };
    case "done": return { title: name ? `¡Muy bien, ${name}!` : "¡Muy bien!", detail: "Por hoy ya está. Descansa." };
    case "week": return { title: "¡Semana completa!", detail: "El lunes empezamos otra." };
    default: return { title: name ? `${name}, ¿entrenamos?` : "¿Entrenamos?", detail: minutes ? `Son unos ${minutes} minutos.` : "Yo te acompaño." };
  }
}

export function screenGreeting(screen: "training" | "progress" | "nutrition" | "settings", streak = 0): Greeting {
  switch (screen) {
    case "training": return { title: "¿Qué entrenamos?", detail: "Elige una o crea la tuya." };
    case "nutrition": return { title: "¿Qué comemos hoy?", detail: "Lo tienes todo aquí." };
    case "settings": return { title: "Ponla a tu gusto", detail: "Cambia lo que quieras." };
    default: return streak > 1
      ? { title: `¡${streak} semanas seguidas!`, detail: "Así se hace." }
      : { title: "Aquí se ve tu esfuerzo", detail: "Entrena y lo verás crecer." };
  }
}

/** Lo que Plus haría justo ahora, en una fila de Hoy: ayuda con lo que acabas de hacer, no un anuncio (`plusStep` en la app). */
export function plusStep(moment: HomeMoment): Greeting {
  if (moment === "done") return { title: "¿Cuánto peso la próxima vez?", detail: "Plus lo calcula con lo que has levantado." };
  if (moment === "week") return { title: "¿Subimos un poco?", detail: "Plus te dice cuánto peso añadir." };
  return { title: "¿Y qué como hoy?", detail: "Plus te prepara las comidas con lo que te gusta." };
}
