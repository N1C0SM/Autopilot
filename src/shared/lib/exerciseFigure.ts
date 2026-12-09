import { exerciseFigureKey } from "@/shared/lib/exerciseGuide";

/**
 * Figura 3D propia de cada ejercicio (Blender, cuerpo MakeHuman CC0, músculo trabajado en dorado):
 * un fotograma fijo para las listas y un bucle corto para la ficha y el entreno. Sustituye a las
 * fotos de stock: todas las fichas se ven del mismo estudio.
 */
// Servidas desde el repositorio (public/exercise-3d) por la CDN de jsDelivr: llegan igual a la web,
// al iPhone y al Mac sin depender de cuándo se publique la web.
export const FIGURE_BASE = "https://cdn.jsdelivr.net/gh/N1C0SM/Autopilot@main/public/exercise-3d";

export function exerciseFigure(input: { name?: string | null; pattern?: string | null; muscleGroup?: string | null }): { image: string; video: string } | null {
  const key = exerciseFigureKey({ name: input.name, movementPattern: input.pattern, muscleGroup: input.muscleGroup });
  if (!key) return null;
  return { image: `${FIGURE_BASE}/${key}.webp`, video: `${FIGURE_BASE}/${key}.mp4` };
}
