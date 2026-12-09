/**
 * Animaciones de Gym Visual con licencia (las del catálogo base `exercises-dataset`, recoloreadas en
 * el dorado de la marca). Se suben desde Admin → Biblioteca a `site-assets/exercise-images/gymvisual/`
 * y mandan sobre la figura 3D propia. La licencia exige mantener «© Gym visual» a la vista en la ficha.
 * La app replica estas reglas en `GymVisual` (TrainView.swift).
 */
export const GYM_VISUAL_FOLDER = "exercise-images/gymvisual/";
export const GYM_VISUAL_CREDIT = "© Gym visual";

/** «0001-2gPfomN.gif» → «0001» (el `id` del catálogo, que es el `source_ref` del ejercicio). */
export const gymVisualRef = (fileName: string): string | null => /^(\d{4})-[^/]+\.(gif|png|apng|jpe?g)$/i.exec(fileName)?.[1] ?? null;

/** ¿Es una animación de Gym Visual subida con su licencia? */
export const isGymVisual = (url: string | null | undefined): boolean => Boolean(url && url.includes(`/${GYM_VISUAL_FOLDER}`));
