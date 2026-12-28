import { CircleCheck, Target } from "lucide-react";
import type { HabitChallenge } from "@/shared/lib/habit";
import { cn } from "@/shared/lib/utils";

const kg = (n: number) => n.toLocaleString("es-ES", { maximumFractionDigits: 2 });

/** El reto de la sesión: una repetición más que tu mejor serie de la última vez. */
export function ChallengeStrip({ challenge, met }: { challenge: HabitChallenge; met: boolean }) {
  const Icon = met ? CircleCheck : Target;
  const target = challenge.kg > 0 ? `${kg(challenge.kg)} kg × ${challenge.reps}` : `${challenge.reps} repeticiones`;
  return (
    <div role="status" className="surface-card mb-3 flex items-center gap-3 px-4 py-3">
      <Icon className="h-5 w-5 shrink-0 text-primary" aria-hidden="true" />
      <p className="min-w-0">
        <span className={cn("block type-footnote font-semibold", met ? "text-primary" : "text-muted-foreground")}>{met ? "Reto superado" : "Reto de hoy"}</span>
        <span className="line-clamp-2 type-subhead font-semibold">{target} en {challenge.exercise}</span>
      </p>
    </div>
  );
}
