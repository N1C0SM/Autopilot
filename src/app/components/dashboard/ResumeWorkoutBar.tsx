import { useEffect, useState } from "react";
import { Dumbbell, Trash2 } from "lucide-react";
import { ACTIVE_WORKOUT_EVENT, readActiveWorkout, type ActiveWorkout } from "@/shared/lib/activeWorkout";
import { discardActiveWorkoutWithUndo } from "@/shared/lib/discardWorkout";
import { hapticTap } from "@/shared/lib/native";

interface Props {
  userId: string;
  onResume: () => void;
}

/**
 * Entreno minimizado: el ejercicio y la serie reanudan al tocar el cuerpo de la píldora;
 * la papelera queda a la derecha, en el lugar de la antigua flecha.
 */
const ResumeWorkoutBar = ({ userId, onResume }: Props) => {
  const [draft, setDraft] = useState<ActiveWorkout | null>(() => readActiveWorkout(userId));
  useEffect(() => {
    const refresh = () => setDraft(readActiveWorkout(userId));
    refresh();
    window.addEventListener(ACTIVE_WORKOUT_EVENT, refresh);
    window.addEventListener("storage", refresh);
    return () => {
      window.removeEventListener(ACTIVE_WORKOUT_EVENT, refresh);
      window.removeEventListener("storage", refresh);
    };
  }, [userId]);
  if (!draft) return null;

  const sets = Object.values(draft.logs).flat().filter((set) => !set.isWarmup);
  const done = sets.filter((set) => set.done).length;
  const exercises = draft.plan.exercises ?? [];
  const pendingExercise = exercises.find((exercise) => (draft.logs[exercise.name] ?? []).some((set) => !set.done && !set.isWarmup))
    ?? exercises.find((exercise) => (draft.logs[exercise.name] ?? []).length > 0)
    ?? null;
  const pendingSet = pendingExercise
    ? (draft.logs[pendingExercise.name] ?? []).find((set) => !set.done && !set.isWarmup)
    : null;
  const exerciseName = pendingExercise
    ? draft.swaps[pendingExercise.name] || pendingExercise.name
    : draft.plan.routine_name?.trim() || "Entreno";
  const weight = pendingSet?.weight.trim() || pendingExercise?.weight.trim() || "0";
  const reps = pendingSet?.reps || pendingExercise?.reps || 0;
  const detail = pendingExercise
    ? `${weight} kg × ${reps}`
    : `${done} de ${sets.length} series`;

  return (
    <div
      className="fixed inset-x-3 z-40 mx-auto max-w-[34rem] animate-in fade-in slide-in-from-bottom-4 md:bottom-6"
      style={{ bottom: "calc(var(--mobile-nav-height) + env(safe-area-inset-bottom, 0px) + 0.5rem)" }}
    >
      <div className="surface-card flex items-center gap-2.5 rounded-[28px] p-2.5 shadow-[0_6px_18px_rgba(0,0,0,0.18)]">
        <button
          type="button"
          aria-label={`Reanudar entrenamiento. ${exerciseName}, ${detail}`}
          onClick={() => { void hapticTap(); onResume(); }}
          className="flex min-h-14 min-w-0 flex-1 items-center gap-3 rounded-full px-3 text-left transition-opacity active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring [touch-action:manipulation]"
        >
          <div className="min-w-0 flex-1">
            <p className="mb-0.5 flex items-center gap-1.5 type-footnote font-semibold text-primary">
              <Dumbbell className="size-4 shrink-0" aria-hidden="true" />
              <span>Entreno</span>
            </p>
            <p className="truncate type-headline">{exerciseName}</p>
            <p className="truncate type-subhead tabular-nums text-muted-foreground">{detail}</p>
          </div>
        </button>
        <button
          type="button"
          aria-label="Descartar entreno"
          onClick={() => { void hapticTap(); discardActiveWorkoutWithUndo(draft); }}
          className="flex size-14 shrink-0 items-center justify-center rounded-full border border-destructive/70 text-destructive transition-opacity active:opacity-60 [touch-action:manipulation]"
        >
          <Trash2 className="size-5" strokeWidth={1.8} aria-hidden="true" />
        </button>
      </div>
    </div>
  );
};

export default ResumeWorkoutBar;
