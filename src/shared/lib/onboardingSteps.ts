/**
 * El cuestionario inicial (12-2026): una pregunta por pantalla y la pantera, que pregunta y contesta a cada respuesta.
 * Mismos textos en la app (`QuizStep` y `QuizReply` en OnboardingView.swift, prueba de paridad). Toda respuesta vuelve
 * luego en el plan; si una pregunta no cambia nada, no se hace.
 */
export const QUIZ_STEPS = [
  { id: "hello", panther: "pantera-explica", title: "¡Ey! Soy la pantera.", detail: "Unas preguntas cortas y tu rutina queda lista." },
  { id: "goal", panther: "pantera-senala", title: "¿Qué quieres conseguir?", detail: "" },
  { id: "focus", panther: "pantera-explica", title: "¿Cómo te gusta entrenar?", detail: "" },
  { id: "mode", panther: "pantera-senala", title: "¿Entrenas solo o con alguien?", detail: "" },
  { id: "days", panther: "pantera-movil", title: "¿Qué días puedes entrenar?", detail: "Elige al menos dos." },
  { id: "minutes", panther: "pantera-senala", title: "¿Cuánto tiempo tienes cada día?", detail: "" },
  { id: "weight", panther: "pantera-movil", title: "¿Cuánto pesas?", detail: "Es para calcular tus calorías. Puedes saltártelo." },
  { id: "try", panther: "pantera-anima", title: "Prueba: apunta tu primera serie.", detail: "Toca el círculo, como si la acabaras de hacer." },
  { id: "building", panther: "pantera-movil", title: "Preparando tu plan…", detail: "" },
  { id: "plan", panther: "pantera-alto", title: "¡Tu plan está listo!", detail: "Crea tu cuenta gratis y lo guardo." },
] as const;
export type QuizStepId = (typeof QUIZ_STEPS)[number]["id"];

export const QUIZ_REPLIES: Record<string, string> = {
  lose_weight: "¡Hecho! A por esa grasa.",
  gain_muscle: "¡Músculo! Mi palabra favorita.",
  recomp: "Menos grasa y más músculo. Me gusta.",
  general_health: "Fuerte y sano. Buena elección.",
  gimnasio: "Hierro. ¡Nos vemos en el gimnasio!",
  calistenia: "Con tu propio cuerpo. ¡Respeto!",
  mixto: "Un poco de todo. No te vas a aburrir.",
  individual: "Tú y yo, entonces.",
  pareja: "¡En equipo se falla menos!",
  "40": "Corto e intenso. Me vale.",
  "55": "Lo justo para hacerlo bien.",
  "75": "¡Vienes con ganas!",
  weight: "¡Listo! Ya puedo calcular tus calorías.",
  try: "¡Eso es! Así de fácil es entrenar conmigo.",
};
export const daysReply = (n: number) => (n < 2 ? null : n === 7 ? "¿Los siete? Deja uno para descansar." : `${n} días a la semana. ¡Eso se cumple!`);

/** El avance ya empieza empezado: abrir la app y saludar también cuenta. */
export const quizProgress = (step: number) => (step + 1) / QUIZ_STEPS.length;
