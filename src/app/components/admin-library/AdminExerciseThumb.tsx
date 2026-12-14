import { ExerciseThumb, type ExerciseThumbSize } from "@/app/components/ExerciseMedia";
import { useExerciseImage } from "@/shared/lib/exerciseLightMedia";
import { WithImageFallback } from "@/app/components/admin-library/WithImageFallback";

/**
 * Miniatura de un ejercicio en Admin → Ejercicios: el medio de la apariencia actual
 * (`exercise_media`: modo claro, modo oscuro o transparente) y, si no hay, la imagen del ejercicio
 * (`image_url`).
 *
 * En una miniatura manda la imagen de lista (`kind = 'image'`), no la animación (`kind = 'loop'`),
 * que es para la ficha: así la fila enseña su miniatura quieta, como el resto de listas de la app.
 * Antes solo miraba `image_url`: un ejercicio con su medio administrado pero sin foto fija salía
 * con la silueta del músculo. Sin ningún medio, la silueta sigue siendo el respaldo (nunca un
 * hueco gris).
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
  // La miniatura de su apariencia manda (su animación solo si no hay imagen); `image_url` es el respaldo.
  const resolved = useExerciseImage(name, image, false);
  return (
    <WithImageFallback image={resolved}>
      {(shown) => <ExerciseThumb own image={shown} video={video} name={name} muscleGroup={muscleGroup} size={size} />}
    </WithImageFallback>
  );
};
