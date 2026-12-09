import { exerciseFigureKey } from "@/shared/lib/exerciseGuide";

/**
 * Figura 3D propia de cada ejercicio (Blender, cuerpo MakeHuman CC0, músculo trabajado en dorado):
 * un fotograma fijo para las listas y un bucle corto para la ficha y el entreno. Sustituye a las
 * fotos de stock: todas las fichas se ven del mismo estudio.
 */
export const FIGURE_BASE = "/exercise-3d";

export function exerciseFigure(input: { name?: string | null; pattern?: string | null; muscleGroup?: string | null }): { image: string; video: string } | null {
  const key = exerciseFigureKey({ name: input.name, movementPattern: input.pattern, muscleGroup: input.muscleGroup });
  if (!key) return null;
  const origin = typeof window !== "undefined" ? window.location.origin : "https://autopilotplan.com";
  return { image: `${origin}${FIGURE_BASE}/${key}.webp`, video: `${origin}${FIGURE_BASE}/${key}.mp4` };
}
