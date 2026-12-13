import { isGymVisual } from "@/shared/lib/gymVisual";
import { isAnimatedImage } from "@/shared/lib/exerciseDrive";

/**
 * Arte de ejercicio (ilustración con fondo quitado o animación): se enseña entero, sin recortar ni
 * ampliar sobre el hueco. Una foto normal sí rellena el marco. Mismo criterio que `ExerciseArtwork`
 * en la app (`Components.swift`).
 */
export const isArtwork = (url?: string | null) =>
  Boolean(url && (isGymVisual(url) || isAnimatedImage(url) || /\.(apng|gif|png)(\?|$)/i.test(url)));
