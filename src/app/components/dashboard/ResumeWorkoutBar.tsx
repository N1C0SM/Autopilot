import { useEffect, useState } from "react";
import { X } from "lucide-react";
import { ACTIVE_WORKOUT_EVENT, readActiveWorkout, type ActiveWorkout } from "@/shared/lib/activeWorkout";
import { discardActiveWorkoutWithUndo } from "@/shared/lib/discardWorkout";
import { hapticTap } from "@/shared/lib/native";

interface Props {
  userId: string;
  onResume: () => void;
}

/**
 * «Entreno a medias» (como `ResumeWorkoutBar` en el iPhone): tarjeta flotante encima de las pestañas,
 * con descartar (con «Deshacer»), el nombre, las series hechas y «Continuar». Es el único aviso del
 * entreno sin terminar: no hay otro arriba en Hoy.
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
  const name = draft.plan.routine_name?.trim() || "Entreno";

  return (
    <div
      className="fixed inset-x-3 z-40 mx-auto max-w-[30rem] animate-in fade-in slide-in-from-bottom-4 md:bottom-6"
      style={{ bottom: "calc(var(--mobile-nav-height) + env(safe-area-inset-bottom, 0px) + 0.5rem)" }}
    >
      <div
        role="button"
        tabIndex={0}
        aria-label={`Entreno en curso, ${done} de ${sets.length} series. Continuar`}
        onClick={() => { void hapticTap(); onResume(); }}
        onKeyDown={(event) => { if (event.key === "Enter" || event.key === " ") { event.preventDefault(); onResume(); } }}
        className="surface-card flex cursor-pointer items-center gap-3 rounded-[26px] p-2.5 shadow-[0_6px_18px_rgba(0,0,0,0.18)] transition-transform duration-150 active:scale-[0.99] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
      >
        <button
          type="button"
          aria-label="Descartar entreno"
          onClick={(event) => { event.stopPropagation(); void hapticTap(); discardActiveWorkoutWithUndo(draft); }}
          className="flex h-8 w-8 shrink-0 items-center justify-center rounded-full bg-foreground/[0.06] text-muted-foreground transition-opacity active:opacity-60"
        >
          <X className="h-3.5 w-3.5" strokeWidth={3} aria-hidden="true" />
        </button>
        <div className="min-w-0 flex-1">
          <p className="type-caption1 font-semibold text-muted-foreground">Entreno a medias</p>
          <p className="truncate text-[17px] font-bold leading-tight">{name}</p>
        </div>
        <span className="type-figure text-[16px] tabular-nums text-muted-foreground">{done}/{sets.length}</span>
        <span className="btn-gold flex h-9 items-center rounded-[10px] bg-primary px-3.5 type-subhead font-semibold text-primary-foreground">
          Continuar
        </span>
      </div>
    </div>
  );
};

export default ResumeWorkoutBar;
