/**
 * Figuras propias de Autopilot (12-2026): figura grafito con el músculo en dorado y fondo transparente,
 * la misma animación en oscuro y en claro. Viven en `public/figuras/` y la miniatura de listas, con más
 * luz en oscuro, en `public/figuras/mini/`. Mismo índice que `BundledFigure` en la app (Components.swift).
 */
const SLUGS: Record<string, string> = {
  "press banca": "press-banca",
  "crunch polea pesado": "crunch-polea",
  "hip thrust barra": "hip-thrust",
  "laterales polea unilateral": "elevacion-lateral-unilateral-polea",
  "pajaro maquina": "pajaros-maquina",
  "pull over polea": "pullover-polea",
  "elevaciones pierna": "elevaciones-piernas",
  "remo maquina agarre neutro": "remo-maquina",
  "remo unilateral hacia cadera": "remo-unilateral-polea",
  "press horizontal mancuernas": "press-horizontal-mancuernas",
  "press banca mancuernas": "press-horizontal-mancuernas",
  "elevacion lateral mancuernas": "elevacion-lateral-mancuernas",
  "elevaciones laterales mancuernas": "elevacion-lateral-mancuernas",
  "remo polea": "remo-unilateral-polea",
  "remo sentado polea": "remo-unilateral-polea",
  "press horizontal barra": "press-banca",
  "press inclinado mancuernas": "press-inclinado-mancuernas",
  "press inclinado maquina": "press-inclinado-maquina",
  "press pecho maquina": "press-pecho-maquina",
  "press horizontal maquina": "press-pecho-maquina",
  "pec deck": "pec-deck",
  "peck deck": "pec-deck",
  "aperturas polea": "aperturas-polea",
  "jalon pecho": "jalon-pecho",
  "jalon pecho agarre ancho": "jalon-pecho",
  "remo unilateral polea": "remo-unilateral-polea",
  "remo maquina": "remo-maquina",
  "remo pecho apoyado": "remo-maquina",
  "pullover polea": "pullover-polea",
  "elevacion lateral unilateral polea": "elevacion-lateral-unilateral-polea",
  "elevacion lateral polea": "elevacion-lateral-unilateral-polea",
  "pajaros maquina": "pajaros-maquina",
  "pajaros polea": "pajaros-polea",
  "curl biceps polea": "curl-biceps-polea",
  "curl martillo": "curl-martillo",
  "extension triceps por encima cabeza": "extension-triceps-cabeza",
  "extension triceps polea": "extension-triceps-polea",
  "extension triceps cuerda": "extension-triceps-polea",
  "prensa": "prensa",
  "extension cuadriceps": "extension-cuadriceps",
  "curl femoral": "curl-femoral",
  "curl femoral tumbado": "curl-femoral",
  "curl femoral sentado": "curl-femoral-sentado",
  "peso muerto rumano": "peso-muerto-rumano-mancuernas",
  "peso muerto rumano mancuernas": "peso-muerto-rumano-mancuernas",
  "hip thrust": "hip-thrust",
  "patada gluteo maquina": "patada-gluteo-maquina",
  "abductores maquina": "abductores-maquina",
  "aductores maquina": "aductores-maquina",
  "gemelos": "gemelos-maquina",
  "gemelos maquina": "gemelos-maquina",
  "crunch polea": "crunch-polea",
  "elevaciones piernas": "elevaciones-piernas",
  "plancha lateral": "plancha-lateral",
  "serratus punch polea": "serratus-punch-polea",
  "serratus punches": "serratus-punch-polea",
  "respiracion 90 90": "respiracion-90-90",
  "movilidad toracica": "movilidad-toracica",
  "paseo suave": "paseo-suave",
  "sentadilla": "sentadilla",
  "sentadilla barra": "sentadilla",
  "sentadilla libre": "sentadilla",
  "sentadilla trasera": "sentadilla",
  "press militar": "press-militar",
  "press militar mancuernas": "press-militar",
  "press hombro": "press-militar",
  "press hombros": "press-militar",
  "press hombro mancuernas": "press-militar",
  "press hombros mancuernas": "press-militar",
};
const FILLERS = new Set(["de", "del", "en", "con", "la", "el", "al", "a"]);

/** La figura de un ejercicio por su nombre (sin tildes, mayúsculas ni preposiciones) o `null`. */
export const figureSlug = (name?: string | null): string | null => {
  const key = (name ?? "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase()
    .split(/[^a-z0-9]+/).filter((w) => w && !FILLERS.has(w)).join(" ");
  return Object.prototype.hasOwnProperty.call(SLUGS, key) ? SLUGS[key] : null;
};

/** La animación (`hero`) o la miniatura quieta de la apariencia actual. */
export const figureImage = (name: string | null | undefined, light: boolean, hero: boolean): string | null => {
  const slug = figureSlug(name);
  if (!slug) return null;
  return hero ? `/figuras/${slug}.webp` : `/figuras/mini/${slug}-${light ? "l" : "d"}.webp`;
};

export const isFigure = (url?: string | null) => Boolean(url?.startsWith("/figuras/"));
/** La animación, no la miniatura. */
export const isFigureAnimation = (url?: string | null) => Boolean(url && /^\/figuras\/[^/]+\.webp$/.test(url));
