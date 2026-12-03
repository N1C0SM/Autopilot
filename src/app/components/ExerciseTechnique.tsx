import { getExerciseGuide } from "@/shared/lib/exerciseGuide";

/**
 * Técnica de un ejercicio en la ficha: pasos numerados, claves y errores que evitar.
 * Mismo patrón que la bienvenida: marca a la izquierda, texto a la derecha, sin cajas.
 */
const ExerciseTechnique = ({
  name,
  movementPattern,
  muscleGroup,
}: {
  name?: string | null;
  movementPattern?: string | null;
  muscleGroup?: string | null;
}) => {
  const guide = getExerciseGuide({ name, movementPattern, muscleGroup });

  return (
    <section className="mt-8" aria-label="Técnica">
      <h3 className="type-kicker text-muted-foreground">Cómo se hace</h3>
      <ol className="mt-3 space-y-3">
        {guide.steps.map((step, i) => (
          <li key={step} className="flex items-start gap-3">
            <span className="w-7 shrink-0 pt-0.5 font-figure text-[18px] font-extrabold tabular-nums text-primary">
              {String(i + 1).padStart(2, "0")}
            </span>
            <p className="min-w-0 pt-0.5 type-body">{step}</p>
          </li>
        ))}
      </ol>

      <h3 className="mt-7 type-kicker text-muted-foreground">En qué fijarte</h3>
      <ul className="mt-3 space-y-2.5">
        {guide.cues.map((cue) => (
          <li key={cue} className="flex items-start gap-3">
            <span aria-hidden="true" className="mt-2.5 h-[2px] w-3 shrink-0 bg-primary" />
            <p className="min-w-0 type-body">{cue}</p>
          </li>
        ))}
      </ul>

      <h3 className="mt-7 type-kicker text-muted-foreground">Evita</h3>
      <ul className="mt-3 space-y-2.5">
        {guide.mistakes.map((mistake) => (
          <li key={mistake} className="flex items-start gap-3">
            <span aria-hidden="true" className="mt-2.5 h-[2px] w-3 shrink-0 bg-muted-foreground/50" />
            <p className="min-w-0 type-body text-muted-foreground">{mistake}</p>
          </li>
        ))}
      </ul>

      <p className="mt-5 type-footnote text-muted-foreground">
        {guide.safety ? `${guide.safety} ` : ""}Si notas dolor, para y consúltalo con un profesional.
      </p>
    </section>
  );
};

export default ExerciseTechnique;
