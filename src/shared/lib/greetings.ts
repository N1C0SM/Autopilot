/** El título de cada pestaña. Encima solo va un dato que sirva (la fecha en Hoy): nunca una frase que describa la pantalla. Igual que `Greeting` en `Habit.swift`: cambia las dos a la vez. */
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

export function screenGreeting(screen: "training" | "progress" | "nutrition" | "settings"): Greeting {
  switch (screen) {
    case "training": return { title: "Entreno", detail: "" };
    case "nutrition": return { title: "Nutrición", detail: "" };
    case "settings": return { title: "Ajustes", detail: "" };
    default: return { title: "Progreso", detail: "" };
  }
}
