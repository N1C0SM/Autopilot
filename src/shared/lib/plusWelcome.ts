/** Textos y avisos de la bienvenida a Plus y del recorrido por la app (los mismos en `OtherViews.swift`). */
export const PLUS_WELCOME = {
  title: "Has desbloqueado Plus",
  menuNote: "Nuevo en tu menú: Nutrición",
};

export interface TourPage {
  section: "home" | "training" | "progress" | "scan"; panther: string; turtle: string; ask: string; title: string; detail: string;
  /** Lo que contesta la tortuga después. */
  reply: string;
  /** Solo para quien ya tiene Nutrición. */
  nutrition?: boolean;
  /** Da paso a la oferta: solo para quien aún no tiene Plus. */
  plus?: boolean;
}
export type TourSection = TourPage["section"];

/** Todas las funciones, en un solo recorrido: la tortuga pregunta y la pantera responde, siempre sobre las pantallas de verdad. */
export const TOUR_PAGES: readonly TourPage[] = [
  {
    section: "home", panther: "pantera-alto", turtle: "tortuga-selfie", ask: "¡Hola! Yo soy la tortuga.",
    title: "¡Ey! Soy la pantera", detail: "Hoy es su primer día en el gimnasio. Ven con nosotras y te lo enseño todo.", reply: "¿Empezamos ya?",
  },
  {
    section: "home", panther: "pantera-movil", turtle: "tortuga-duda", ask: "Es mi primer día. ¿Qué hago?",
    title: "Pulsa «Empezar»", detail: "Cada día te digo qué entrenar. Tú solo pulsas y empiezas.", reply: "¡Ah, qué fácil!",
  },
  {
    section: "home", panther: "pantera-explica", turtle: "tortuga-press-arriba", ask: "La última vez levanté 60…",
    title: "Toca el número y cámbialo", detail: "Aquí pones los kilos que levantas. A la izquierda ves los de la última vez.", reply: "62,5. Madre mía…",
  },
  {
    section: "home", panther: "pantera-senala", turtle: "tortuga-duda", ask: "¡Hecho! ¿Y ahora?",
    title: "Toca la casilla", detail: "Así marcas que has terminado. El descanso empieza solo.", reply: "Uf… qué bien me viene.",
  },
  {
    section: "home", panther: "pantera-explica", turtle: "tortuga-duda", ask: "Esa era solo para calentar",
    title: "Toca el número de la serie", detail: "Elige «Calentamiento» y no cuenta. Así de fácil.", reply: "¡Marcada!",
  },
  {
    section: "home", panther: "pantera-anima", turtle: "tortuga-press-arriba", ask: "¡Quiero hacer otra!",
    title: "Toca «Añadir serie»", detail: "Te sale una más, igual que la anterior.", reply: "¡Una más y me voy!",
  },
  {
    section: "home", panther: "pantera-anima", turtle: "tortuga-salta", ask: "¿Todo esto lo he movido yo?",
    title: "¡Más de 5.000 kilos!", detail: "Al terminar ves lo que has hecho y lo puedes compartir.", reply: "¡Esto se lo mando a mi madre!",
  },
  {
    section: "training", panther: "pantera-explica", turtle: "tortuga-press-arriba", ask: "¿Y mañana qué me toca?",
    title: "Aquí están tus rutinas", detail: "Una rutina son tus entrenos de la semana. Tócala para verla o cambiarla.", reply: "¿Mañana también? Vale…",
  },
  {
    section: "training", panther: "pantera-movil", turtle: "tortuga-duda", ask: "¿Puedo hacer una mía?",
    title: "Haz la tuya", detail: "Le pones nombre y añades tu primera sesión.", reply: "Pecho y espalda. Suena bien.",
  },
  {
    section: "training", panther: "pantera-explica", turtle: "tortuga-press-arriba", ask: "¿Y qué ejercicios pongo?",
    title: "Mete tus ejercicios", detail: "Toca «Añadir ejercicios» y elige los que te gusten.", reply: "Press banca y remo. ¡Toma!",
  },
  {
    section: "training", panther: "pantera-senala", turtle: "tortuga-duda", ask: "¿Tres series o cuatro?",
    title: "Elige cuántas series", detail: "Toca el ejercicio y luego el más o el menos.", reply: "Cuatro… ya me duele.",
  },
  {
    section: "training", panther: "pantera-movil", turtle: "tortuga-duda", ask: "¿Y si me da pereza pensar?",
    title: "Usa una ya hecha", detail: "En Comunidad hay rutinas listas. Tú solo eliges.", reply: "¡Cuántas hay!",
  },
  {
    section: "training", panther: "pantera-senala", turtle: "tortuga-salta", ask: "¡Me gusta esta!",
    title: "Toca «Aplicar al plan»", detail: "Y ya es tu rutina de la semana.", reply: "Apuntada.",
  },
  {
    section: "training", panther: "pantera-anima", turtle: "tortuga-press-arriba", ask: "Hoy quiero ir por libre",
    title: "Elige y entrena", detail: "En los tres puntos, «Entreno vacío». Tocas los ejercicios que quieras y listo.", reply: "¡Un poquito de todo!",
  },
  {
    section: "training", panther: "pantera-explica", turtle: "tortuga-duda", ask: "¿Y esto cómo se hace?",
    title: "Búscalo y te lo enseño", detail: "En los tres puntos, «Biblioteca de ejercicios». Ves el movimiento y los músculos.", reply: "Ah, ¡era así!",
  },
  {
    section: "scan", panther: "pantera-senala", turtle: "tortuga-selfie", ask: "¡Hay que escanearse, no se piensa!",
    title: "Hazte una foto", detail: "El escáner mira tu cuerpo y te dice qué mejorar.", reply: "¡Allá voy!",
  },
  {
    section: "scan", panther: "pantera-movil", turtle: "tortuga-selfie", ask: "¿Cómo me pongo?",
    title: "De pie y de frente", detail: "Que se te vea de cuerpo entero. Tus fotos son privadas.", reply: "Salgo guapísima.",
  },
  {
    section: "scan", panther: "pantera-explica", turtle: "tortuga-duda", ask: "¡Yo quiero estar como tú!",
    title: "Elige a quién parecerte", detail: "Te digo cuánto te falta para estar así.", reply: "Así, pero con caparazón.",
  },
  {
    section: "scan", panther: "pantera-anima", turtle: "tortuga-salta", ask: "¿Un 7,4? ¡Notable!",
    title: "Esta es tu nota", detail: "Va del 0 al 10. Debajo tienes lo que puedes mejorar.", reply: "¡Y sin estudiar!",
  },
  {
    section: "progress", panther: "pantera-anima", turtle: "tortuga-salta", ask: "¿Se me nota ya?",
    title: "Mira cómo mejoras", detail: "Tu peso, tus récords y tu fuerza. Se actualizan solos.", reply: "¡Mira cómo sube!",
  },
  {
    section: "progress", panther: "pantera-anima", turtle: "tortuga-salta", ask: "¿Y si una semana no puedo?",
    title: "No pierdes la racha", detail: "Entrenas cada semana y sube. Si un mes fallas una, te la guardo.", reply: "Menos mal.",
  },
  {
    section: "progress", panther: "pantera-senala", turtle: "tortuga-press-arriba", ask: "¡Quiero todas las medallas!",
    title: "Entrena y gánalas", detail: "Cuanto más entrenas, más consigues. Aquí ves las que te faltan.", reply: "¡Ya voy, ya voy!",
  },
  {
    section: "home", panther: "pantera-explica", turtle: "tortuga-duda", ask: "¿Y hoy qué como?",
    title: "Esto te toca hoy", detail: "Comidas solo con lo que te gusta. Cuando la comes, la marcas.", reply: "¡Qué hambre!", nutrition: true,
  },
  {
    section: "home", panther: "pantera-movil", turtle: "tortuga-selfie", ask: "¡Quiero salir yo!",
    title: "Ponte una foto", detail: "La tuya, o la cara de una de nosotras. En Ajustes › Perfil.", reply: "¡Qué planta tengo!",
  },
  {
    section: "home", panther: "pantera-explica", turtle: "tortuga-duda", ask: "¿Y si quiero saber qué comer?",
    title: "Eso te lo da Plus", detail: "Te digo qué comer cada día, solo con lo que te gusta.", reply: "¡Eso me interesa!", plus: true,
  },
  {
    section: "home", panther: "pantera-senala", turtle: "tortuga-press-arriba", ask: "¿Y cuánto levanto mañana?",
    title: "También te lo digo", detail: "Con Plus miro lo que has hecho y te pongo los kilos que tocan.", reply: "¡Entonces lo quiero!", plus: true,
  },
];
/** El saludo para quien acaba de crear la cuenta: ya conoce a la pantera del cuestionario. */
export const TOUR_FRESH = { title: "¡Esta es tu app!", detail: "Tu plan ya está puesto. ¿Entrenamos o te la enseño antes?" };
export const TOUR_PLUS = { ask: "¡Lo quiero todo!", title: "¡De 60 a 62,5!", detail: "Con Plus subes tú también. Pruébalo 7 días gratis." };

export const OPEN_TOUR = "autopilot:tour";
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
