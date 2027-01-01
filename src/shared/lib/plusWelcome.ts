/** Textos y avisos de la bienvenida a Plus y del recorrido por la app (los mismos en `OtherViews.swift`). */
export const PLUS_WELCOME = {
  title: "Has desbloqueado Plus",
  menuNote: "Nuevo en tu menú: Nutrición",
};

export interface TourPage {
  section: "home" | "training" | "progress" | "scan" | "library" | "nutrition" | "settings" | "friends"; panther: string; turtle: string; ask: string; title: string; detail: string;
  /** Lo que contesta la tortuga después. */
  reply: string;
  /** Lo que tocas tú, en orden (`data-tour`). */
  taps?: readonly string[];
  /** El entreno de práctica, en vez de la pestaña. */
  scene?: "workout";
  /** Solo para quien ya tiene Nutrición. */
  nutrition?: boolean;
  /** Da paso a la oferta: solo para quien aún no tiene Plus. */
  plus?: boolean;
}
export type TourSection = TourPage["section"];

/**
 * El recorrido (31-12-2026): la pantera dice qué tocar, lo tocas tú sobre la pantalla de verdad, te felicita y sigue sola
 * con lo siguiente. Primero, de dónde sale la rutina y cómo se ve cada día; luego, todas las funciones, y al final lo que añade Plus a quien no lo tiene. Nada se guarda. Los mismos textos en `AppTour` de la app.
 */
export const TOUR_PAGES: readonly TourPage[] = [
  {
    section: "home", panther: "pantera-alto", turtle: "tortuga-selfie", ask: "¡Hola! Yo soy la tortuga.",
    title: "¡Ey! Soy la pantera", detail: "Te enseño la app entera. Yo te digo qué tocar y lo haces tú.", reply: "¿Empezamos ya?",
  },
  {
    section: "home", panther: "pantera-explica", turtle: "tortuga-duda", ask: "¿Y esta rutina de dónde sale?",
    title: "Esta rutina es tuya", detail: "Te la hice con lo que me contaste al empezar: tu objetivo, tus días y tu material.", reply: "¡Ah, por eso preguntabas!",
  },
  {
    section: "home", panther: "pantera-movil", turtle: "tortuga-duda", ask: "¿Hago lo mismo todos los días?",
    title: "Cada día, un entreno", detail: "Esta tarjeta es la de hoy. Deslízala y ves la del día siguiente.", reply: "¡Mañana toca otra cosa!", taps: ["day"],
  },
  {
    section: "home", panther: "pantera-senala", turtle: "tortuga-duda", ask: "¿Y estos números de arriba?",
    title: "Es tu semana", detail: "Relleno, ya entrenaste. Gris, te toca. Sin color, descansas.", reply: "Vale, vuelvo a hoy.", taps: ["today"],
  },
  {
    section: "home", panther: "pantera-movil", turtle: "tortuga-press-arriba", ask: "¿Y para entrenar?",
    title: "Empieza por aquí", detail: "Cuando vayas a entrenar, pulsa «Empezar». Yo te voy guiando.", reply: "¡Ah, qué fácil!", taps: ["start"],
  },
  {
    section: "home", panther: "pantera-explica", turtle: "tortuga-press-arriba", ask: "La última vez levanté 60…",
    title: "Pon tus kilos", detail: "Toca el número y cámbialo por lo que levantas hoy.", reply: "62,5. Madre mía…", taps: ["kg0"], scene: "workout",
  },
  {
    section: "home", panther: "pantera-senala", turtle: "tortuga-duda", ask: "¡Hecho! ¿Y ahora?",
    title: "Marca la serie", detail: "Cuando la termines, toca su casilla. El descanso empieza solo.", reply: "Uf… qué bien me viene.", taps: ["check0"], scene: "workout",
  },
  {
    section: "home", panther: "pantera-explica", turtle: "tortuga-duda", ask: "¿Cuánto descanso?",
    title: "Descansa lo que te haga falta", detail: "El tiempo baja solo y te aviso al acabar. Con «+15» te das más.", reply: "¡Quince segundos más!", taps: ["rest"], scene: "workout",
  },
  {
    section: "home", panther: "pantera-anima", turtle: "tortuga-press-arriba", ask: "¡Quiero hacer otra!",
    title: "¿Una más?", detail: "Añade las series que quieras con este botón.", reply: "¡Una más y me voy!", taps: ["addSet"], scene: "workout",
  },
  {
    section: "home", panther: "pantera-anima", turtle: "tortuga-salta", ask: "¿Y si vengo todas las semanas?",
    title: "Esa es tu racha", detail: "Suma una semana cada vez que cumples. Dentro está el calendario con todos tus entrenos.", reply: "¡No la pienso perder!", taps: ["streak"],
  },
  {
    section: "training", panther: "pantera-explica", turtle: "tortuga-press-arriba", ask: "¿Dónde veo la semana entera?",
    title: "Aquí están tus rutinas", detail: "La de arriba es la de esta semana. Tócala, ves todos sus días y empiezas el que quieras.", reply: "Hoy hago el de piernas. O no.",
  },
  {
    section: "training", panther: "pantera-senala", turtle: "tortuga-duda", ask: "¿Y si no me gusta un ejercicio?",
    title: "Cámbialo cuando quieras", detail: "En los tres puntos, «Editar mi semana»: ejercicios, series, descansos y días.", reply: "¡Fuera las sentadillas!",
  },
  {
    section: "training", panther: "pantera-alto", turtle: "tortuga-press-arriba", ask: "¿Y si hoy voy a mi aire?",
    title: "Entrena sin rutina", detail: "También en los tres puntos. Vas eligiendo ejercicios y se guarda igual.", reply: "¡Hoy mando yo!",
  },
  {
    section: "training", panther: "pantera-movil", turtle: "tortuga-duda", ask: "¿Puedo hacer una mía?",
    title: "Crea la tuya", detail: "Con el «+» haces una rutina nueva. Luego la pones en tu semana o la publicas.", reply: "Pecho y espalda. Suena bien.", taps: ["newRoutine"],
  },
  {
    section: "training", panther: "pantera-movil", turtle: "tortuga-duda", ask: "¿Y si me da pereza pensar?",
    title: "Usa una ya hecha", detail: "En Comunidad hay rutinas listas, nuestras y de otra gente.", reply: "¡Cuántas hay!", taps: ["trainTab"],
  },
  {
    section: "library", panther: "pantera-explica", turtle: "tortuga-duda", ask: "¿Y si no sé hacer un ejercicio?",
    title: "Míralo aquí", detail: "Todos los ejercicios: cómo se hacen y qué músculos trabajan.", reply: "¡Así que era así!",
  },
  {
    section: "scan", panther: "pantera-senala", turtle: "tortuga-selfie", ask: "¡Hay que escanearse, no se piensa!",
    title: "Hazte una foto", detail: "El escáner mira tu cuerpo y te dice qué mejorar. Tus fotos son privadas.", reply: "¡Allá voy!", taps: ["scanStart"],
  },
  {
    section: "scan", panther: "pantera-anima", turtle: "tortuga-salta", ask: "¿Y qué me dice?",
    title: "Te pone nota", detail: "Del 0 al 10, y dos cosas que mejorar.", reply: "¡Y sin estudiar!", plus: true,
  },
  {
    section: "scan", panther: "pantera-anima", turtle: "tortuga-salta", ask: "¿Y qué me dice?",
    title: "Tu físico, a fondo", detail: "Tu nota y cada músculo. Con «Aplicar todo» ajusta tu rutina y tus comidas.", reply: "¡Y sin estudiar!", nutrition: true,
  },
  {
    section: "scan", panther: "pantera-movil", turtle: "tortuga-selfie", ask: "¿Y dentro de un mes?",
    title: "Compara tus fotos", detail: "Repite la foto cada mes. Se guardan aquí y puedes ver dos juntas.", reply: "¡Ese soy yo!",
  },
  {
    section: "progress", panther: "pantera-anima", turtle: "tortuga-salta", ask: "¿Se me nota ya?",
    title: "Tus músculos suben de nivel", detail: "Cuanto más entrenas uno, más sube. Aquí ves cuáles van por detrás.", reply: "¡Mira cómo sube!",
  },
  {
    section: "progress", panther: "pantera-senala", turtle: "tortuga-press-arriba", ask: "¿Cuál ha sido mi mejor día?",
    title: "Tus mejores marcas", detail: "Lo máximo que has hecho en cada ejercicio, con su gráfica. Se guarda solo.", reply: "¡Ese disco es mío!",
  },
  {
    section: "progress", panther: "pantera-alto", turtle: "tortuga-salta", ask: "¿Me dais una medalla?",
    title: "Tus logros", detail: "Ganas uno al entrenar más días, mover más kilos o mantener la racha.", reply: "¡Me la cuelgo ya!",
  },
  {
    section: "friends", panther: "pantera-explica", turtle: "tortuga-duda", ask: "Mi primo dice que entrena más",
    title: "Invítale y lo vemos", detail: "Aquí están tus amigos y tus grupos. Entras siempre con el icono de las dos personas, arriba.", reply: "¡Se va a enterar!",
  },
  {
    section: "settings", panther: "pantera-movil", turtle: "tortuga-duda", ask: "¿Y si cambio de objetivo?",
    title: "Todo se cambia en Ajustes", detail: "Se abre tocando tu foto, arriba. Tu objetivo, tus días y tus avisos están ahí.", reply: "Lo apunto. Bueno, no hace falta.",
  },
  {
    section: "nutrition", panther: "pantera-senala", turtle: "tortuga-duda", ask: "¿Y esta rueda qué es?",
    title: "Tu día en una rueda", detail: "Son las calorías que te tocan hoy por tu peso y tu objetivo. Al lado, tu proteína, tus hidratos y tus grasas.", reply: "¡Quiero llenarla!", nutrition: true,
  },
  {
    section: "nutrition", panther: "pantera-explica", turtle: "tortuga-duda", ask: "¿Y hoy qué como?",
    title: "Esto te toca hoy", detail: "Tus comidas del día, hechas solo con lo que te gusta y sin tus alergias. Juntas suman lo de la rueda.", reply: "¡Qué hambre!", nutrition: true,
  },
  {
    section: "nutrition", panther: "pantera-movil", turtle: "tortuga-duda", ask: "¿Y cuánto me pongo?",
    title: "Qué lleva cada una", detail: "Toca una comida y ves sus ingredientes, con los gramos de cada uno.", reply: "¡Ah, así no peso a ojo!", nutrition: true, taps: ["meal"],
  },
  {
    section: "nutrition", panther: "pantera-senala", turtle: "tortuga-salta", ask: "¡Ya me la he comido!",
    title: "Márcala al comerla", detail: "Toca su casilla y la rueda se llena con lo que llevas.", reply: "¡Mira cómo sube!", nutrition: true, taps: ["mealCheck"],
  },
  {
    section: "nutrition", panther: "pantera-explica", turtle: "tortuga-duda", ask: "¿Y si no me gusta?",
    title: "Cambia tus comidas", detail: "En los tres puntos eliges cuántas haces al día, qué te gusta y tus alergias. Y te las hago nuevas.", reply: "¡Sin brócoli, por favor!", nutrition: true, taps: ["mealMenu"],
  },
  {
    section: "home", panther: "pantera-senala", turtle: "tortuga-press-arriba", ask: "¿Y cuánto levanto mañana?",
    title: "Los kilos los pongo yo", detail: "Miro lo que has hecho y te digo cuánto levantar la próxima vez.", reply: "¡Tú mandas!", scene: "workout", nutrition: true,
  },
  {
    section: "home", panther: "pantera-alto", turtle: "tortuga-duda", ask: "¿Y si luego se me olvida todo?",
    title: "Pregúntame lo que quieras", detail: "Estoy siempre en la interrogación, arriba. Te digo si se puede y te lo enseño.", reply: "¡Te voy a freír a preguntas!", taps: ["help"],
  },
  {
    section: "home", panther: "pantera-alto", turtle: "tortuga-salta", ask: "¿Y todo esto cuánto cuesta?",
    title: "Hasta aquí, todo gratis", detail: "Tu rutina, tus registros, el escáner básico y tu progreso. Ahora, lo que añade Plus.", reply: "¡A ver, a ver!", plus: true,
  },
  {
    section: "nutrition", panther: "pantera-explica", turtle: "tortuga-duda", ask: "¿Y si quiero saber qué comer?",
    title: "Eso te lo da Plus", detail: "Te digo qué comer cada día, solo con lo que te gusta.", reply: "¡Eso me interesa!", plus: true,
  },
  {
    section: "scan", panther: "pantera-senala", turtle: "tortuga-selfie", ask: "¿Y qué músculo me falta?",
    title: "El escáner, a fondo", detail: "Con Plus lo ves músculo a músculo y ajusta tu rutina y tus comidas.", reply: "¡Espalda, voy a por ti!", plus: true,
  },
  {
    section: "home", panther: "pantera-senala", turtle: "tortuga-press-arriba", ask: "¿Y cuánto levanto mañana?",
    title: "También te lo digo", detail: "Con Plus miro lo que has hecho y te pongo los kilos que tocan.", reply: "¡Entonces lo quiero!", scene: "workout", plus: true,
  },
];
/** Lo que hay que tocar en cada paso, dicho en corto. */
export const TOUR_HINTS: Record<string, string> = {
  "day": "Desliza la tarjeta",
  "today": "Toca el día de hoy",
  "streak": "Toca la llama",
  "start": "Toca «Empezar»",
  "kg0": "Toca el 60",
  "check0": "Toca la casilla",
  "help": "Toca la interrogación",
  "rest": "Toca el descanso",
  "num1": "Toca el 2",
  "kind-warmup": "Toca «Calentamiento»",
  "addSet": "Toca «Añadir serie»",
  "addSession": "Toca «Añadir la primera sesión»",
  "newRoutine": "Toca el «+»",
  "addExercise": "Toca «Añadir ejercicios»",
  "trainTab": "Toca «Comunidad»",
  "apply": "Toca «Poner en mi semana»",
  "scanStart": "Toca el botón de escanear",
  "meal": "Toca la primera comida",
  "mealCheck": "Toca su casilla",
  "mealMenu": "Toca los tres puntos"
};
/** Lo que dice la pantera cuando lo haces. */
export const TOUR_PRAISE = ["¡Muy bien!", "¡Eso es!", "¡Así se hace!", "¡Perfecto!"];
/** El saludo para quien acaba de crear la cuenta: ya conoce a la pantera del cuestionario. */
export const TOUR_FRESH = { title: "¡Esta es tu app!", detail: "Tu rutina ya está hecha con tus respuestas. ¿Entrenamos o te enseño la app antes?" };
export const TOUR_PLUS = { ask: "¡Lo quiero todo!", title: "¡De 60 a 62,5!", detail: "Con Plus subes tú también. Pruébalo 7 días gratis." };

/** Recién activado Plus, «Ver Nutrición» la enseña con la pantera (`AppTour.nutrition` en la app). */
export const NUTRITION_TOUR = ["Tu día en una rueda", "Esto te toca hoy", "Qué lleva cada una", "Márcala al comerla", "Cambia tus comidas"].map((title) => ({ title }));

export const OPEN_TOUR = "autopilot:tour";
/** Lleva a la oferta de Plus desde cualquier pantalla. */
export const OPEN_PLUS = "autopilot:plus";
export const OPEN_PLUS_WELCOME = "autopilot:plus-welcome";

const read = (key: string) => { try { return localStorage.getItem(key); } catch { return null; } };
const write = (key: string, value: string) => { try { localStorage.setItem(key, value); } catch { /* sin almacenamiento */ } };
const plusKey = (userId: string) => `autopilot:plus-access:${userId}`;

/** Guarda si hay Plus y dice si se acaba de activar: solo al pasar de «no» conocido a «sí», nunca a quien ya lo tenía. */
export function plusJustUnlocked(userId: string, hasPlus: boolean) {
  const before = read(plusKey(userId));
  write(plusKey(userId), hasPlus ? "1" : "0");
  return hasPlus && before === "0";
}
/** Tras un pago confirmado, el panel celebra aunque sea la primera vez que se abre. */
export const expectPlusWelcome = (userId: string) => write(plusKey(userId), "0");

/** Cuentas de menos de una semana que no lo han visto en este navegador: a quien ya usa la app no se le repite. */
export function takeFirstTour(userId: string, createdAt: string | undefined, now = Date.now()) {
  const key = `autopilot:tour-seen:${userId}`;
  if (!createdAt || now - Date.parse(createdAt) >= 7 * 86_400_000 || read(key)) return false;
  write(key, "1");
  return true;
}
