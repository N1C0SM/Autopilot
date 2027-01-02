/** El chat de la pantera (31-12-2026): entiende la pregunta por sus palabras, responde al momento y sin conexión
 *  (de respaldo cuando la IA de `help-chat` no contesta), y «Enséñamelo» abre el recorrido solo con esos pasos (títulos de `TOUR_PAGES`; «*», entero). Los mismos temas en
 *  `HelpTopic` (OtherViews.swift): se cambian a la vez. */
export interface HelpTopic { id: string; question: string; keys: readonly string[]; answer: string; free?: string; steps: readonly string[] }
export const HELP_HELLO = "Dime qué necesitas, con tus palabras. Te lo explico y te lo enseño.";
export const HELP_UNKNOWN = "Ahora mismo no sé contestarte a eso. Dímelo de otra forma o prueba en un rato.";
/** Lo principal, para quien entra por primera vez; el resto se pregunta. */
export const TOUR_CORE: readonly string[] = ["¡Ey! Soy la pantera", "Esta rutina es tuya", "Cada día, un entreno", "Empieza por aquí", "Pon tus kilos", "Marca la serie", "Aquí están tus rutinas", "Hazte una foto", "Tus músculos suben de nivel", "Esto te toca hoy", "Pregúntame lo que quieras", "Hasta aquí, todo gratis", "Eso te lo da Plus"];
export const HELP_TOPICS: readonly HelpTopic[] = [
  { id: "origen", question: "¿De dónde sale mi rutina?", keys: ["de donde sale", "de donde viene", "quien hizo", "quien ha hecho", "por que me sale", "porque me sale", "por que esta rutina", "quien me puso"],
    answer: "Te la hice yo con lo que me contaste al empezar: tu objetivo, tus días y tu material. Puedes cambiarla cuando quieras.", steps: [] },
  { id: "dias", question: "¿Cómo veo el entreno de mañana?", keys: ["manana", "otro dia", "otros dias", "dia siguiente", "desliz", "que me toca", "esta semana", "numeros de arriba"],
    answer: "Desliza la tarjeta de Hoy, o toca un día arriba. Relleno es entrenado, gris es que te toca y sin color, descanso.", steps: ["Cada día, un entreno", "Es tu semana"] },
  { id: "empezar", question: "¿Cómo empiezo a entrenar?", keys: ["empez", "empiez", "comenz", "comienz", "iniciar", "hacer el entreno", "terminar entreno", "acabar entreno", "finaliz"],
    answer: "Pulsa «Empezar» en la tarjeta de Hoy. Cuando termines, «Finalizar» lo guarda todo.", steps: ["Empieza por aquí", "Pon tus kilos", "Marca la serie"] },
  { id: "kilos", question: "¿Dónde apunto los kilos?", keys: ["kilo", "kg", "apunt", "anot", "registr", "repeticion", "reps", "poner el peso", "cambiar el peso", "pongo el peso"],
    answer: "Dentro del entreno, toca el número de la serie y escribe. Si ya entrenaste antes, sale lo de la última vez.", steps: ["Pon tus kilos", "Marca la serie"] },
  { id: "series", question: "¿Puedo hacer más series?", keys: ["mas series", "otra serie", "anadir serie", "anado serie", "agregar serie", "quitar serie", "borrar serie", "eliminar serie", "marc", "casilla", "serie"],
    answer: "Sí. Con «Añadir serie» sumas las que quieras. Al acabar cada una, toca su casilla.", steps: ["Marca la serie", "¿Una más?"] },
  { id: "tipo", question: "¿Cómo marco una serie de calentamiento?", keys: ["calent", "calenta", "calentamiento", "al fallo", "dropset", "drop set", "superserie", "super serie", "biserie", "tipo de serie", "bajando peso"],
    answer: "Sí, se puede. Toca el número de la serie y elige calentamiento, al fallo o bajando peso. Ahí mismo haces superseries.", steps: ["Di qué tipo de serie es"] },
  { id: "descanso", question: "¿Cómo cambio el descanso?", keys: ["descans", "cronometro", "temporizador", "segundos entre", "minutos entre", "sonido", "alarma"],
    answer: "Empieza solo al marcar la serie. Puedes sumar o quitar 15 segundos, o saltarlo. El sonido del final se elige en Ajustes, «Tu forma de entrenar».", steps: ["Descansa lo que te haga falta"] },
  { id: "compartir", question: "¿Puedo compartir mi entreno?", keys: ["compart", "instagram", "historias", "tarjeta para", "ensenar mi entreno"],
    answer: "Sí. Al terminar te salen unas tarjetas con lo que has hecho. Eliges una y la mandas donde quieras, también al chat de un grupo tuyo.", steps: ["¡Más de 5.000 kilos!"] },
  { id: "racha", question: "¿Qué es la racha?", keys: ["racha", "llama", "fuego", "calendario", "historial", "entrenos pasados", "entrenos anteriores", "que hice"],
    answer: "Las semanas seguidas que has cumplido. Toca la llama de Hoy y verás el calendario con todos tus entrenos.", steps: ["Esa es tu racha"] },
  { id: "cambiar", question: "¿Puedo cambiar un ejercicio?", keys: ["cambiar ejercicio", "cambiar un ejercicio", "cambio un ejercicio", "cambio ejercicio", "quitar ejercicio", "quitar un ejercicio", "quito un ejercicio", "otro ejercicio", "sustitu", "modific", "editar", "edito", "no me gusta", "mover un dia", "cambiar de dia", "cambiar el dia", "cambiar rutina", "cambiar la rutina", "cambio la rutina", "maquina ocupada"],
    answer: "Sí. En Entreno, toca los tres puntos y «Editar mi semana»: cambias ejercicios, series, descansos y días.", steps: ["Cámbialo cuando quieras"] },
  { id: "libre", question: "¿Puedo entrenar sin rutina?", keys: ["sin rutina", "libre", "a mi aire", "improvis", "vacio"],
    answer: "Sí. En los tres puntos de Entreno, «Entrenar sin rutina». Vas eligiendo ejercicios y se guarda igual.", steps: ["Entrena sin rutina"] },
  { id: "crear", question: "¿Puedo crear mi rutina?", keys: ["crear", "creo", "nueva rutina", "rutina nueva", "propia", "hacer una rutina", "hacer mi rutina", "hago una rutina", "rutina mia", "portada"],
    answer: "Sí. En Entreno, el «+». Le pones nombre y foto, añades sesiones y ejercicios, y la pones en tu semana.", steps: ["Crea la tuya", "Mete tus ejercicios"] },
  { id: "publicar", question: "¿Puedo publicar mi rutina?", keys: ["public", "publi", "publ", "subir mi rutina", "subir rutina", "subo mi rutina", "compartir mi rutina", "compartir rutina"],
    answer: "Sí. En «Mis rutinas», toca los tres puntos de la tuya y «Publicar en la comunidad». La revisamos y sale con tu nombre.", steps: ["Crea la tuya", "Usa una ya hecha"] },
  { id: "pasar", question: "¿Puedo pasarle mi rutina a un amigo?", keys: ["pasar rutina", "pasarle", "pasar mi rutina", "rutina a un amigo", "rutina con un amigo", "rutina con mi amigo", "misma rutina"],
    answer: "Sí. En los tres puntos de la rutina, «Compartir»: se la pasas a un amigo o mandas un enlace a quien quieras. Le sale en Entreno para guardarla, sin tus kilos.", steps: ["Aquí están tus rutinas"] },
  { id: "comunidad", question: "¿Hay rutinas ya hechas?", keys: ["comunidad", "ya hecha", "hechas", "plantilla", "push pull", "ppl", "full body", "torso pierna", "rutinas de otr", "copiar una rutina"],
    answer: "Sí. En Entreno, «Comunidad». Ábrela, mírala y con un toque la pones en tu semana.", steps: ["Usa una ya hecha", "Ponla en tu semana"] },
  { id: "tecnica", question: "¿Cómo se hace un ejercicio?", keys: ["como se hace", "como hago el", "como hago la", "como hacer el", "como hacer la", "tecnica", "video", "gif", "animacion", "biblioteca", "lista de ejercicios", "todos los ejercicios", "que musculo trabaja"],
    answer: "Toca su dibujo y verás el movimiento, los pasos y los músculos. Están todos en la biblioteca, en los tres puntos de Entreno.", steps: ["Míralo aquí"] },
  { id: "escaner", question: "¿Cómo funciona el escáner?", keys: ["escan", "scan", "fisico", "mi cuerpo", "grasa", "nota", "analiz", "foto"],
    answer: "En Progreso, «Cuerpo». Te haces una foto y te digo tu nota, cada músculo y qué mejorar. Con Plus, además, ajusto tu plan con «Aplicar todo».",
    free: "En Progreso, «Cuerpo». Te haces una foto y te digo tu nota y dos cosas que mejorar. Tienes uno cada 4 semanas. Con Plus, los que quieras y músculo a músculo.", steps: ["Hazte una foto", "Te pone nota", "Tu físico, a fondo"] },
  { id: "comparar", question: "¿Puedo comparar mis fotos?", keys: ["comparar foto", "comparar mis", "comparo mis", "comparar las foto", "antes y despues", "dos fotos", "fotos antiguas", "mis escaneres"],
    answer: "Sí. En Progreso, «Cuerpo», abre una foto y toca «Comparar» para verla junto a otra.", steps: ["Compara tus fotos"] },
  { id: "privado", question: "¿Quién ve mis fotos?", keys: ["quien ve", "privad", "privacidad", "seguras", "borrar mis datos", "borrar cuenta", "borrar mi cuenta", "eliminar cuenta", "eliminar mi cuenta", "exportar", "mis datos"],
    answer: "Solo tú. En Ajustes puedes descargar tus datos o eliminar tu cuenta cuando quieras.", steps: [] },
  { id: "musculos", question: "¿Cómo suben mis músculos?", keys: ["musculo", "nivel", "rango", "bronce", "plata", "platino", "diamante"],
    answer: "Entrenándolos. Cada músculo sube de nivel cuando mejoras tus marcas. Lo ves en Progreso.", steps: ["Tus músculos suben de nivel"] },
  { id: "marcas", question: "¿Dónde veo mis récords?", keys: ["marca", "record", "1rm", "maximo", "grafica", "evolucion", "progreso", "estadistica", "mejorad", "mejorando"],
    answer: "En Progreso, «Mejores marcas»: lo máximo de cada ejercicio, con su gráfica. Se guarda solo.", steps: ["Tus mejores marcas"] },
  { id: "logros", question: "¿Qué logros hay?", keys: ["logro", "medalla", "premio", "insignia"],
    answer: "Desde tu primer entreno hasta mover lo que pesa la Estación Espacial. Cada uno te da algo: un icono para la app, una foto de perfil, un sonido de descanso o una tarjeta para compartir. Están en Progreso.", steps: ["Tus logros"] },
  { id: "amigos", question: "¿Cómo añado a un amigo?", keys: ["amig", "nombre de usuario", "mi usuario", "solicitud", "invit", "colega", "clan", "ranking", "competir", "vs"],
    answer: "Toca el icono de las dos personas, arriba del todo. En «Amigos» escribes su nombre de usuario y, cuando acepte, ya sois amigos: os pasáis rutinas y os veis en los grupos. Con Plus, además, tenéis ranking y comparáis músculos. El tuyo se cambia en tu perfil.", steps: ["Invítale y lo vemos"] },
  { id: "grupos", question: "¿Puedo hacer un grupo con mis amigos?", keys: ["grupo", "chat con", "hablar con mis", "mensaje", "ranking con varios", "ranking entre", "varios amigos"],
    answer: "Sí. Toca el icono de las dos personas, arriba, y «Crear un grupo»: le pones nombre, eliges a quién y, cuando acepten, ya estáis dentro: tenéis un chat, se avisa solo cuando alguien entrena o gana una medalla y, con el «+», mandáis fotos, vuestro último entreno o escáner y rutinas que los demás guardan de un toque. Si te equivocas, mantén pulsado tu mensaje y «Eliminar para todos»: desaparece para todo el grupo, sin dejar rastro. Con Plus, además, competís por días, por músculos y por medallas, y os comparáis músculo a músculo. Quien lo crea lo administra: pone la foto, el nombre y la descripción, añade o saca gente y puede nombrar a otros. Si solo tienes uno, ese icono abre su chat directamente. Puedes estar en diez.", steps: ["Invítale y lo vemos"] },
  { id: "bloquear", question: "¿Cómo bloqueo o denuncio a alguien?", keys: ["bloque", "denunci", "acos", "ofensiv", "me molesta"],
    answer: "Toca a esa persona, en Amigos o dentro del grupo: ahí tienes «Denunciar» y «Bloquear». Si la bloqueas, dejáis de veros y no puede pedirte amistad; no se lo decimos. Se deshace en Ajustes, «Privacidad y mis datos».", steps: [] },
  { id: "sugerencias", question: "¿Cómo os digo una idea?", keys: ["suger", "idea para", "una idea", "propon", "feedback", "opinion", "quej", "no funciona", "algo falla", "un fallo", "un error"],
    answer: "En Ajustes, «Sugerencias». Escríbelo como te salga: lo leemos todo.", steps: [] },
  { id: "avisos", question: "¿Me avisas para entrenar?", keys: ["avis", "notific", "recordat", "recuerd", "alarma"],
    answer: "En el iPhone, sí: entreno y descanso, amigos y chat, racha, comidas (con Plus) y escáner. En Ajustes, «Privacidad y mis datos», eliges cuáles.", steps: ["Yo te aviso"] },
  { id: "ajustes", question: "¿Cómo cambio mi objetivo?", keys: ["objetivo", "ajustes", "configur", "dias a la semana", "dias por semana", "cuantos dias", "perfil", "mi nombre", "altura", "mi peso", "peso corporal", "cuanto peso yo", "modo oscuro", "modo claro", "apariencia", "icono", "contrasena", "perder peso", "ganar musculo", "material", "lesion"],
    answer: "En Ajustes: toca tu foto, arriba en Hoy. Ahí cambias objetivo, días, peso, aspecto y contraseña.", steps: ["Todo se cambia en Ajustes"] },
  { id: "comida", question: "¿Qué tengo que comer?", keys: ["comer", "comida", "como hoy", "nutricion", "dieta", "caloria", "proteina", "macro", "alerg", "receta", "desayun", "cena", "menu"],
    answer: "Está en Nutrición: tus comidas de hoy, solo con lo que te gusta. Cuántas haces, tus gustos y tus alergias se cambian en sus tres puntos.",
    free: "Tus calorías y macros los tienes gratis en Hoy. Las comidas de cada día, con lo que te gusta, son de Plus.", steps: ["Tu día en una rueda", "Esto te toca hoy", "Qué lleva cada una", "Márcala al comerla", "Cambia tus comidas"] },
  { id: "subir", question: "¿Cuánto peso tengo que levantar?", keys: ["cuanto levant", "cuanto peso", "cuantos kilos", "que peso", "subir peso", "subo peso", "subir de peso", "progresion", "proxima vez"],
    answer: "Te lo pongo yo en el entreno, según lo que hiciste la última vez.",
    free: "Te sale lo que levantaste la última vez. Con Plus calculo yo cuánto te toca subir.", steps: [] },
  { id: "plus", question: "¿Qué me da Plus?", keys: ["plus", "precio", "cuesta", "cuanto vale", "pagar", "pago", "gratis", "suscri", "cancel", "prueba", "tarjeta de credito"],
    answer: "Ya tienes el escáner completo, tus comidas, cuánto subir de peso y más estadísticas. Se gestiona en Ajustes, en «Autopilot Plus».",
    free: "Tus comidas de cada día, el escáner completo, cuánto subir de peso y más estadísticas. Entrenar, tus rutinas y tu progreso son gratis.", steps: [] },
  { id: "salud", question: "¿Se conecta con Apple Salud?", keys: ["salud", "health", "apple watch", "reloj", "garmin", "strava", "smartwatch"],
    answer: "En el iPhone, tus entrenos se guardan en Apple Salud. App para el reloj, Garmin o Strava todavía no hay.", steps: [] },
  { id: "dolor", question: "Me duele al entrenar", keys: ["duele", "dolor", "lesionad", "me he hecho dano", "molestia"],
    answer: "Si te duele, para y no fuerces. Yo no puedo decirte qué tienes: mejor un fisio o un médico. Mientras, puedes quitar ese ejercicio de tu semana.", steps: [] },
  { id: "tour", question: "Enséñame la app entera", keys: ["toda la app", "app entera", "tutorial", "recorrido", "como funciona la app", "como va esto", "como va la app", "ayuda", "no entiendo", "perdid"],
    answer: "Claro. Te la enseño paso a paso, y puedes saltarla cuando quieras.", steps: ["*"] },
];

const plain = (text: string) => ` ${text.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/[^a-z0-9]+/g, " ").trim()}`;

/** El tema que mejor encaja: gana el que más letras reconoce de la pregunta. */
export function findHelp(text: string): HelpTopic | null {
  const said = plain(text);
  let best: HelpTopic | null = null, top = 0;
  for (const topic of HELP_TOPICS) {
    const score = topic.keys.reduce((sum, key) => sum + (said.includes(` ${key}`) ? key.length : 0), 0);
    if (score > top) { best = topic; top = score; }
  }
  return best;
}

/** Un paso de la demostración: cuál es y, si lo cuenta la IA, qué dice la pantera ahí. */
export interface HelpStep { title: string; say?: string }
/** Todos los pasos que se pueden enseñar, con lo que resuelven. */
export const HELP_STEPS: readonly { title: string; about: string }[] = [...new Set(HELP_TOPICS.flatMap((topic) => topic.steps))].filter((title) => title !== "*")
  .map((title) => ({ title, about: HELP_TOPICS.filter((topic) => topic.steps.includes(title)).map((topic) => topic.question).join(" ") }));
