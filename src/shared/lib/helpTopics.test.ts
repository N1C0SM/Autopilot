import { describe, expect, it } from "vitest";
import { readFileSync } from "node:fs";
import { findHelp, HELP_HELLO, HELP_TOPICS, HELP_UNKNOWN, TOUR_CORE } from "@/shared/lib/helpTopics";
import { TOUR_PAGES } from "@/shared/lib/plusWelcome";

const app = readFileSync("native/Autopilot/Features/Other/OtherViews.swift", "utf8");

describe("El chat de la pantera", () => {
  it("entiende preguntas escritas de cualquier manera", () => {
    for (const [said, id] of [
      ["como cambio un ejercicio", "cambiar"], ["no me gusta este ejercicio, puedo quitarlo?", "cambiar"], ["¿Puedo CREAR una rutina?", "crear"],
      ["como publico mi rutina en la comunidad", "publicar"], ["q como hoy", "comida"], ["donde pongo los kg", "kilos"], ["cuanto cuesta", "plus"],
      ["cómo cancelo la suscripción", "plus"], ["que es la racha", "racha"], ["se puede entrenar sin rutina", "libre"], ["cuanto peso tengo que levantar", "subir"],
      ["como invito a un amigo", "amigos"], ["qué hago mañana", "dias"], ["por qué me sale esta rutina", "origen"], ["como se hace el press banca", "tecnica"],
      ["quien ve mis fotos", "privado"], ["funciona con apple watch", "salud"], ["como hago una serie de calentamiento", "tipo"], ["puedo comparar mis fotos", "comparar"],
      ["cambiar mi objetivo", "ajustes"], ["me duele el hombro", "dolor"], ["como funciona el escaner", "escaner"], ["modo oscuro", "ajustes"], ["donde veo mis records", "marcas"],
      ["cuanto descanso", "descanso"], ["hay rutinas ya hechas", "comunidad"], ["como empiezo", "empezar"],
    ]) expect(findHelp(said)?.id, said).toBe(id);
    expect(findHelp("asdf qwer")).toBeNull();
    for (const topic of HELP_TOPICS) expect(findHelp(topic.question)?.id, topic.question).toBe(topic.id);
  });

  it("los mismos temas en la app, y cada paso existe en el recorrido", () => {
    for (const text of [HELP_HELLO, HELP_UNKNOWN, ...HELP_TOPICS.flatMap((t) => [t.question, t.answer, ...(t.free ? [t.free] : []), ...t.keys])]) expect(app, text).toContain(`"${text}"`);
    for (const step of [...TOUR_CORE, ...HELP_TOPICS.flatMap((t) => t.steps)]) if (step !== "*") expect(app, step).toContain(`title: "${step}"`);
    const web = new Set(TOUR_PAGES.map((page) => page.title));
    for (const step of TOUR_CORE) expect(web.has(step), step).toBe(true);
  });

  it("«Enséñamelo» solo sale en funciones de la app, no en consejos, precios ni dudas", () => {
    for (const said of ["me duele el hombro", "cuanto cuesta", "quien ve mis fotos", "cuanto peso tengo que levantar", "por qué me sale esta rutina", "funciona con apple watch"]) expect(findHelp(said)?.steps, said).toEqual([]);
    for (const said of ["como cambio un ejercicio", "como funciona el escaner", "como invito a un amigo"]) expect(findHelp(said)?.steps.length, said).toBeGreaterThan(0);
  });
});
