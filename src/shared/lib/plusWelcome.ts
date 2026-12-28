/** Textos y avisos de la bienvenida a Plus y del recorrido por la app (los mismos en `OtherViews.swift`). */
export const PLUS_WELCOME = {
  title: "Has desbloqueado Plus",
  menuNote: "Nuevo en tu menú: Nutrición",
};

/** La tortuga pregunta (`ask`) y la pantera responde; en cada paso, las dos van cambiando de gesto. */
export const TOUR_PAGES = [
  { section: "home", tab: "home", panther: ["pantera-explica", "pantera-senala"], turtle: ["tortuga-duda", "tortuga-movil"], ask: "¿Y hoy qué me toca?", title: "Tu sesión, lista cada día", detail: "Abres Hoy y sabes qué toca. Un toque y empiezas." },
  { section: "training", tab: "training", panther: ["pantera-encoge", "pantera-explica"], turtle: ["tortuga-press-arriba", "tortuga-press-abajo"], ask: "¿Y si quiero otros ejercicios?", title: "Tus rutinas, a tu manera", detail: "Aquí está tu semana. Cambia ejercicios o crea la tuya." },
  { section: "progress", tab: "progress", panther: ["pantera-anima", "pantera-senala"], turtle: ["tortuga-sentadilla", "tortuga-salta"], ask: "¡Hoy he movido más!", title: "Mira cómo avanzas", detail: "Tu racha, tus logros y tus récords, semana a semana." },
  { section: "scan", tab: "progress", panther: ["pantera-alto", "pantera-encoge"], turtle: ["tortuga-selfie", "tortuga-dominada"], ask: "¿Qué tal estoy?", title: "Escanea tu físico", detail: "Con tus fotos, te dice cómo estás y qué mejorar." },
] as const;
export type TourSection = (typeof TOUR_PAGES)[number]["section"];
export const TOUR_PLUS = { title: "Y con Plus, mucho más", detail: "Pruébalo 7 días gratis." };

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
