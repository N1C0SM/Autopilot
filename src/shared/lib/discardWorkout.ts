import { toast } from "sonner";
import { supabase } from "@/shared/integrations/supabase/client";
import { clearActiveWorkout, clearPendingOfflineSeries, type ActiveWorkout } from "@/shared/lib/activeWorkout";

/**
 * Descarta el entreno a medias al momento, sin aviso ni «Deshacer»: limpia el borrador local y sus
 * series pendientes, y borra las del servidor. Es el mismo descarte definitivo que en la app
 * («Descartar» en la tarjeta de Hoy y en la barra del entreno).
 */
export async function discardActiveWorkout(draft: ActiveWorkout, onChange?: () => void) {
  clearActiveWorkout(draft.userId);
  onChange?.();
  clearPendingOfflineSeries(draft.userId);
  const { error } = await supabase
    .from("workout_logs")
    .delete()
    .eq("user_id", draft.userId)
    .eq("day_label", draft.plan.day)
    .eq("logged_at", draft.date);
  if (error) toast.error("No se pudieron borrar las series del servidor. Comprueba la conexión.");
}
