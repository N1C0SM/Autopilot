import { toast } from "sonner";
import { supabase } from "@/shared/integrations/supabase/client";
import { clearActiveWorkout, clearPendingOfflineSeries, saveActiveWorkout, type ActiveWorkout } from "@/shared/lib/activeWorkout";

const UNDO_MS = 5000;

/**
 * Descarta el entreno a medias al momento, con «Deshacer» durante 5 s (como en el iPhone), en vez
 * de preguntar antes. Las series del servidor solo se borran cuando pasa ese margen sin deshacer.
 */
export function discardActiveWorkoutWithUndo(draft: ActiveWorkout, onChange?: () => void) {
  let undone = false;
  clearActiveWorkout(draft.userId);
  onChange?.();
  const timer = window.setTimeout(async () => {
    if (undone) return;
    clearPendingOfflineSeries(draft.userId);
    const { error } = await supabase
      .from("workout_logs")
      .delete()
      .eq("user_id", draft.userId)
      .eq("day_label", draft.plan.day)
      .eq("logged_at", draft.date);
    if (error) toast.error("No se pudieron borrar las series del servidor. Comprueba la conexión.");
  }, UNDO_MS);
  toast("Entreno descartado", {
    duration: UNDO_MS,
    action: {
      label: "Deshacer",
      onClick: () => {
        undone = true;
        window.clearTimeout(timer);
        saveActiveWorkout(draft);
        onChange?.();
      },
    },
  });
}
