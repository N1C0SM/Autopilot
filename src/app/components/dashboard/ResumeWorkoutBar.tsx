import { useEffect, useState } from "react";
import { Dumbbell, X } from "lucide-react";
import { ACTIVE_WORKOUT_EVENT, readActiveWorkout, type ActiveWorkout } from "@/shared/lib/activeWorkout";
import { discardActiveWorkout } from "@/shared/lib/discardWorkout";
import { hapticTap } from "@/shared/lib/native";
import {
  AlertDialog, AlertDialogAction, AlertDialogCancel, AlertDialogContent, AlertDialogDescription, AlertDialogFooter,
  AlertDialogHeader, AlertDialogTitle,
} from "@/shared/components/ui/alert-dialog";

interface Props {
  userId: string;
  onResume: () => void;
}

/**
 * Entreno a medias, sobre la barra de pestañas y con su mismo cristal, como el reproductor de Música:
 * tocarlo continúa el entreno y la equis lo descarta (con confirmación).
 */
const ResumeWorkoutBar = ({ userId, onResume }: Props) => {
  const [draft, setDraft] = useState<ActiveWorkout | null>(() => readActiveWorkout(userId));
  const [confirming, setConfirming] = useState(false);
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
    ? weight === "0" ? `${reps} repeticiones` : `${weight} kg × ${reps}`
    : `${done} de ${sets.length} series`;

  return (
    <div
      className="fixed inset-x-3 z-40 mx-auto max-w-[34rem] animate-in fade-in slide-in-from-bottom-4 md:bottom-6"
      style={{ bottom: "calc(var(--mobile-nav-height) + max(env(safe-area-inset-bottom, 0px), var(--mobile-nav-offset)) + 0.5rem)" }}
    >
      <div className="flex h-12 items-center rounded-full border border-foreground/10 bg-[hsl(var(--card)/0.72)] shadow-[0_8px_30px_rgba(0,0,0,0.25)] backdrop-blur-2xl backdrop-saturate-150">
        <button
          type="button"
          aria-label={`Reanudar entrenamiento. ${exerciseName}, ${detail}`}
          onClick={() => { void hapticTap(); onResume(); }}
          className="flex h-full min-w-0 flex-1 items-center gap-3 rounded-full pl-4 text-left transition-opacity active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring [touch-action:manipulation]"
        >
          <Dumbbell className="size-[18px] shrink-0 text-primary" aria-hidden="true" />
          <span className="min-w-0 flex-1">
            <span className="block truncate type-subhead font-semibold">{exerciseName}</span>
            <span className="block truncate text-[13px] leading-4 tabular-nums text-muted-foreground">{detail}</span>
          </span>
          <span className="shrink-0 type-subhead font-semibold text-primary">Continuar</span>
        </button>
        <button
          type="button"
          aria-label="Descartar entreno"
          onClick={() => { void hapticTap(); setConfirming(true); }}
          className="flex h-11 w-12 shrink-0 items-center justify-center rounded-full transition-opacity active:opacity-60 [touch-action:manipulation]"
        >
          <X className="size-[18px]" strokeWidth={2.2} aria-hidden="true" />
        </button>
      </div>
      <AlertDialog open={confirming} onOpenChange={setConfirming}>
        <AlertDialogContent>
          <AlertDialogHeader>
            <AlertDialogTitle>¿Descartar este entreno?</AlertDialogTitle>
            <AlertDialogDescription>Perderás las series que has anotado.</AlertDialogDescription>
          </AlertDialogHeader>
          <AlertDialogFooter>
            <AlertDialogCancel>Cancelar</AlertDialogCancel>
            <AlertDialogAction className="bg-destructive text-destructive-foreground" onClick={() => void discardActiveWorkout(draft)}>
              Descartar
            </AlertDialogAction>
          </AlertDialogFooter>
        </AlertDialogContent>
      </AlertDialog>
    </div>
  );
};

export default ResumeWorkoutBar;
