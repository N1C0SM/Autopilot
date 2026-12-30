/**
 * El cuestionario inicial (12-2026): una pregunta por pantalla y la pantera, que pregunta y contesta a cada respuesta.
 * Mismos textos en la app (`QuizStep` y `QuizReply` en OnboardingView.swift, prueba de paridad). Toda respuesta vuelve
 * luego en el plan; si una pregunta no cambia nada, no se hace.
 */
export const QUIZ_STEPS = [
  { id: "hello", panther: "pantera-alto", title: "¡Ey! Soy la pantera.", detail: "Yo te preparo la rutina. Tú solo entrenas." },
  { id: "name", panther: "pantera-explica", title: "¿Cómo te llamas?", detail: "" },
  { id: "goal", panther: "pantera-explica", title: "¿Qué quieres conseguir?", detail: "" },
  { id: "focus", panther: "pantera-anima", title: "¿Cómo te gusta entrenar?", detail: "" },
  { id: "mode", panther: "pantera-explica", title: "¿Entrenas solo o con alguien?", detail: "" },
  { id: "days", panther: "pantera-explica", title: "¿Qué días puedes entrenar?", detail: "Elige al menos dos." },
  { id: "minutes", panther: "pantera-anima", title: "¿Cuánto tiempo tienes cada día?", detail: "" },
  { id: "weight", panther: "pantera-explica", title: "¿Cuánto pesas?", detail: "Es para calcular tus calorías. Puedes saltártelo." },
  { id: "try", panther: "pantera-anima", title: "Prueba: apunta tu primera serie.", detail: "Toca la casilla, como si la acabaras de hacer." },
  { id: "building", panther: "pantera-movil", title: "Preparando tu plan…", detail: "" },
  { id: "plan", panther: "pantera-alto", title: "¡Tu plan está listo!", detail: "Mira lo que te he preparado." },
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

/** La pantera te llama por tu nombre: al saludarte y en las preguntas. */
export const nameReply = (name: string) => `¡Mucho gusto, ${name}!`;
/** Con tu nombre delante: «Nico, ¿qué quieres conseguir?». */
export const withName = (name: string, text: string) => (name ? `${name}, ${text.replace(/^([¿¡]?)(.)/, (_, sign: string, first: string) => sign + first.toLowerCase())}` : text);
/** Las pantallas en las que te llama por tu nombre (en todas cansaría). */
export const NAMED_STEPS: readonly string[] = ["goal", "days", "plan"];
/** En el saludo se elige cómo empezar; con la foto, la pantera te mira primero y luego pregunta lo que falta (`PhotoStart` en la app). */
export const START_COPY = {
  questions: "Con unas preguntas", questionsDetail: "Un minuto y tienes rutina",
  photo: "Con una foto", photoDetail: "Miro tu físico y empezamos por ahí",
} as const;
export const PHOTO_COPY = {
  title: "Déjame verte.", detail: "De frente, cuerpo entero y con buena luz.",
  consent: "Acepto que Autopilot analice mi foto con inteligencia artificial, solo para preparar mi plan.",
  missingPhoto: "Haz o elige una foto.", missingConsent: "Marca la casilla para poder mirar tu foto.",
  action: "Analizar mi foto", skip: "Mejor con preguntas", next: "Montar mi rutina",
  doneTitle: "Ya te tengo visto.", doneDetail: "Ahora dime cuándo entrenas y te monto la rutina.",
  error: "No he podido mirar bien la foto. Prueba con otra o sigue con las preguntas.",
  proposal: "Por tu foto, yo elegiría la marcada.",
} as const;
/** Crear la cuenta: el último paso, con tu plan delante. */
export const ACCOUNT_COPY = {
  title: "guardo tu plan", titleAlone: "Guardo tu plan",
  detail: "Dime tu correo y una contraseña, y es tuyo para siempre.",
  codeTitle: "Mira tu correo",
  button: "Guardar mi plan", codeButton: "Entrar",
} as const;
