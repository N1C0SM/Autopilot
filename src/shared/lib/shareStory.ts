import { durationParts, groupedInt } from "@/shared/lib/workoutSummaryFormat";

/**
 * Historias para compartir (entreno y scan): el mismo lienzo de 1080 × 1920, los mismos márgenes
 * seguros (nada importante en la franja de arriba ni en la de abajo que tapa Instagram) y la misma
 * rejilla en la web (canvas) y en la app (`ShareStory` en ShareStory.swift, a 360 × 640 pt ×3).
 * Todas las posiciones verticales son el centro de cada línea, salvo `hero` (línea base de la cifra).
 */
export const STORY = {
  width: 1080,
  height: 1920,
  /** Margen lateral seguro. */
  side: 96,
  /** Foto de arriba: de 0 a `visualEnd`, fundida al fondo desde `fadeFrom`, antes del texto. */
  visualEnd: 1120,
  fadeFrom: 380,
  /** Sin foto: los músculos como barras doradas, en esta caja. */
  figureTop: 270,
  figureHeight: 460,
  /** Texto alineado a la izquierda, como las pantallas de la app: contexto (34), título (76) y su línea (38). */
  eyebrow: 850,
  title: 924,
  subtitle: 994,
  /** Etiqueta de la cifra protagonista (34) y la cifra, en su línea base y su tamaño. */
  heroLabel: 1078,
  hero: 1258,
  heroSize: 190,
  /** Lo que mejora, en dorado (38), y la línea que lo separa de las cifras. */
  highlight: 1312,
  divider: 1370,
  /** Cifras de apoyo (76) y sus etiquetas (32). */
  stats: 1432,
  statLabel: 1490,
  /** Firma en una línea: el icono con el nombre (40) y autopilotplan.com (32). */
  mark: 1604,
  url: 1604,
} as const;

/** La web, al pie de todo lo que sale de Autopilot (sin la palabra «Autopilot»). */
export const STORY_URL = "autopilotplan.com";

export interface WorkoutStoryStatsInput {
  volumeKg: number;
  sets: number;
  exercises: number;
  muscles: string[];
  /** Duración real (sin pausas); sin dato, la cuenta de músculos. */
  durationMs?: number | null;
}

/**
 * Las dos o tres cifras de apoyo de la historia del entreno, sin repetir la protagonista: Series
 * (si la protagonista es el volumen), Ejercicios y Minutos (u Horas) o, sin duración, Músculos.
 * Con su singular. Igual que `WorkoutShareCard.stats` en la app.
 */
export function workoutStoryStats(p: WorkoutStoryStatsInput): [string, string][] {
  const stats: [string, string][] = [];
  if (p.volumeKg > 0) stats.push([groupedInt(p.sets), p.sets === 1 ? "Serie" : "Series"]);
  stats.push([groupedInt(p.exercises), p.exercises === 1 ? "Ejercicio" : "Ejercicios"]);
  if (p.durationMs && p.durationMs > 0) {
    const d = durationParts(p.durationMs);
    stats.push([d.value, d.unit === "h" ? "Horas" : d.value === "1" ? "Minuto" : "Minutos"]);
  } else if (p.muscles.length) {
    stats.push([groupedInt(p.muscles.length), p.muscles.length === 1 ? "Músculo" : "Músculos"]);
  }
  return stats.slice(0, 3);
}
