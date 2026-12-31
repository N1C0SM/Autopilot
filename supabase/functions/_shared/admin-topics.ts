/** Lo que hay en Admin, para el chat del dueño: la IA de `help-chat` sabe a dónde mandarle y, si no contesta, la app responde
 *  con esto. Mismas secciones que `adminNav.ts`; las palabras, en `AppSection.adminWords` (app): se cambian a la vez. */
export interface AdminTopic { section: string; title: string; about: string; keys: readonly string[] }
export const ADMIN_HELLO = "Pregúntame lo que quieras: tus números, qué hacer ahora o cómo funciona algo.";
export const ADMIN_UNKNOWN = "Ahora mismo no puedo contestarte a eso: la IA no responde. Prueba en un rato.";
export const ADMIN_TOPICS: readonly AdminTopic[] = [
  { section: "users", title: "Usuarios", about: "La lista de cuentas: su plan, su rutina, y cambiarles el plan o borrarlas.", keys: ["usuario", "cliente", "borrar cuenta", "eliminar cuenta", "cuenta de prueba"] },
  { section: "alerts", title: "Avisos", about: "Lo que espera una respuesta tuya: rutinas por revisar, cancelaciones y el lanzamiento.", keys: ["aviso", "notificacion", "cancela"] },
  { section: "routines", title: "Rutinas", about: "Las de Comunidad: crearlas, publicarlas y aceptar o rechazar las que envía la gente.", keys: ["rutina", "comunidad", "publicar"] },
  { section: "exercises", title: "Ejercicios", about: "La ficha, la foto y la animación de cada ejercicio.", keys: ["ejercicio", "animacion", "gif", "biblioteca"] },
  { section: "rules", title: "Reglas", about: "Series, repeticiones y descansos que tiene que cumplir toda rutina.", keys: ["regla", "series", "repeticion", "descanso"] },
  { section: "physiques", title: "Físicos", about: "Los físicos objetivo que se pueden elegir en el escáner.", keys: ["fisico", "objetivo del escaner"] },
  { section: "acquisition", title: "Crecimiento", about: "De dónde llega la gente, cuántos se registran y cuánto dejan.", keys: ["crecimiento", "captacion", "de donde llega", "instagram", "tiktok", "enlace"] },
  { section: "money", title: "Dinero", about: "Lo que te queda al mes, tus gastos, tus metas y con cuántos usuarios cubres gastos.", keys: ["dinero", "gano", "ganar", "gasto", "beneficio", "meta", "iva", "comision", "punto muerto"] },
  { section: "feedback", title: "Sugerencias", about: "Lo que la gente pide desde Ajustes y por qué cancela Plus.", keys: ["sugerencia", "feedback", "opinion", "que pide", "por que cancela", "motivo"] },
  { section: "products", title: "Planes y precios", about: "El precio y lo que incluye cada plan, y qué planes se ven.", keys: ["precio", "plan", "plus", "coach"] },
  { section: "payments", title: "Pagos", about: "Si los pagos son de prueba o reales.", keys: ["pago", "stripe", "cobro", "cobrar"] },
  { section: "reminders", title: "Recordatorios de pago", about: "Correos a quien tiene un pago pendiente.", keys: ["recordatorio", "pendiente de pago", "moroso"] },
  { section: "roadmap", title: "Roadmap", about: "Lo que falta para lanzar la versión y lo que viene después.", keys: ["roadmap", "lanzar", "lanzamiento", "version", "que falta", "tarea"] },
  { section: "landing", title: "Página web", about: "Textos y fotos de la web, los botones de las tiendas y las claves de IA.", keys: ["web", "landing", "app store", "google play", "clave", "deepseek", "openai"] },
  { section: "look", title: "Iconos y fotos", about: "El icono de la app, los que se pueden elegir y las fotos de perfil.", keys: ["icono", "logo", "foto de perfil", "avatar"] },
  { section: "blog", title: "Blog", about: "Escribir y publicar artículos.", keys: ["blog", "articulo"] },
  { section: "drive", title: "Libros", about: "Tus archivos y los libros que vendes.", keys: ["libro", "archivo", "ebook"] },
  { section: "emails", title: "Correos", about: "Los correos que envía la app: verlos, cambiarlos y si han llegado.", keys: ["correo", "email", "mail"] },
  { section: "trainers", title: "Entrenadores", about: "Quién puede llevar clientes.", keys: ["entrenador"] },
];

/** La sección que mejor encaja con lo escrito, o nada. */
export function findAdminTopic(text: string): AdminTopic | null {
  const said = ` ${text.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/[^a-z0-9ñ]+/g, " ")} `;
  let best: AdminTopic | null = null, top = 0;
  for (const topic of ADMIN_TOPICS) {
    const score = topic.keys.reduce((sum, key) => sum + (said.includes(` ${key}`) ? key.length : 0), 0);
    if (score > top) { best = topic; top = score; }
  }
  return best;
}
