import { ExerciseThumb, type ExerciseThumbSize } from "@/app/components/ExerciseMedia";
import { useExerciseImage } from "@/shared/lib/exerciseLightMedia";
import { WithImageFallback } from "@/app/components/admin-library/WithImageFallback";

/**
 * Miniatura de un ejercicio en Admin → Ejercicios: la misma imagen que la ficha, es decir el medio
 * de la apariencia actual (`exercise_media`: modo claro, modo oscuro o transparente) y, si no hay,
 * la imagen del ejercicio (`image_url`).
 *
 * Antes solo miraba `image_url`: un ejercicio con su animación administrada pero sin foto fija
 * salía con la silueta del músculo, aunque en su ficha sí se viera. Sin ninguna de las dos, la
 * silueta sigue siendo el respaldo (nunca un hueco gris).
 */
export const AdminExerciseThumb = ({
  name,
  image,
  video,
  muscleGroup,
  size = "md",
}: {
  name: string;
  image?: string | null;
  video?: string | null;
  muscleGroup?: string | null;
  size?: ExerciseThumbSize;
}) => {
  // La del medio de la apariencia manda (también su animación); `image_url` es el respaldo.
  const resolved = useExerciseImage(name, image, true);
  return (
    <WithImageFallback image={resolved}>
      {(shown) => <ExerciseThumb own image={shown} video={video} name={name} muscleGroup={muscleGroup} size={size} />}
    </WithImageFallback>
  );
};
