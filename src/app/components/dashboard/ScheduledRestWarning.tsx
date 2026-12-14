import { Button } from "@/shared/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogTitle } from "@/shared/components/ui/dialog";
import { sessionLine, sessionMuscles, sessionName } from "@/shared/lib/sessionSummary";
import { formatTrainingTitle } from "@/shared/lib/trainingDisplay";
import type { DayPlan } from "@/shared/types/training";
import restPhoto from "@/shared/assets/landing/problem-sunset.jpg";

interface Props {
  open: boolean;
  day: string;
  completedToday: boolean;
  nextSession?: DayPlan;
  tomorrowSession?: DayPlan;
  onOpenChange: (open: boolean) => void;
  onContinue: () => void;
  onEditPlan: () => void;
  onKeepRest: () => void;
}

/** Aviso a pantalla completa antes de convertir un día programado de descanso en un entreno puntual. */
const ScheduledRestWarning = ({ open, day, completedToday, nextSession, tomorrowSession, onOpenChange, onContinue, onEditPlan, onKeepRest }: Props) => {
  const highlightedSession = completedToday && tomorrowSession ? tomorrowSession : nextSession;
  const nextSessionTitle = highlightedSession
    ? highlightedSession.day_title?.trim()
      || (highlightedSession.type === "gimnasio" ? sessionName(formatTrainingTitle(highlightedSession.routine_name, highlightedSession.muscle_focus)) : highlightedSession.sport)
      || "Entrenamiento"
    : null;
  const nextSessionDetail = highlightedSession
    ? highlightedSession.type === "gimnasio" ? sessionMuscles(highlightedSession) || sessionLine(highlightedSession) : sessionLine(highlightedSession)
    : null;
  const nextSessionLabel = completedToday
    ? tomorrowSession ? "Mañana te toca" : highlightedSession ? `Siguiente sesión · ${highlightedSession.day}` : null
    : highlightedSession ? "Siguiente en tu plan" : null;

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent
        dismissible={false}
        className="!fixed !inset-0 !left-0 !top-0 !m-0 !flex !h-[100dvh] !max-h-none !w-screen !max-w-none !translate-x-0 !translate-y-0 !gap-0 !overflow-y-auto !rounded-none !border-0 !p-0 !shadow-none sm:!inset-0 sm:!m-0 sm:!h-[100dvh] sm:!max-h-none sm:!max-w-none sm:!rounded-none sm:!border-0 sm:!p-0"
      >
        <div className="mx-auto flex min-h-full w-full max-w-[680px] flex-1 flex-col gap-4 px-5 pb-[max(1.25rem,var(--safe-bottom))] pt-[max(3.75rem,var(--safe-top))] sm:px-8 sm:pt-12">
          <div className="relative flex min-h-[clamp(17rem,39vh,22rem)] flex-col justify-end overflow-hidden rounded-[28px] bg-card px-5 pb-5 pt-20 sm:px-7 sm:pb-7">
            <img
              src={restPhoto}
              alt=""
              aria-hidden="true"
              decoding="async"
              className="absolute inset-0 h-full w-full object-cover object-[30%_40%]"
            />
            <span aria-hidden="true" className="absolute inset-0 bg-[linear-gradient(to_top,rgb(0_0_0/0.95)_0%,rgb(0_0_0/0.68)_42%,rgb(0_0_0/0.08)_100%)]" />
            <div className="relative">
              <p className="type-footnote font-semibold text-white/75">{day} · descanso programado</p>
              <DialogTitle className="mt-2 type-figure text-foreground">
                {completedToday ? "Ya has entrenado hoy" : "Hoy toca recuperar"}
              </DialogTitle>
              <DialogDescription className="mt-2 max-w-[42ch] type-subhead text-white/80">
                {completedToday
                  ? "Tu sesión de hoy ya está hecha. Si entrenas otra vez, será un extra y tu rutina se queda como está."
                  : "Si entrenas hoy, será un extra: tu rutina se queda como está."}
              </DialogDescription>
            </div>
          </div>

          {nextSessionLabel && nextSessionTitle && nextSessionDetail && (
            <div className="rounded-card bg-card px-4 py-3.5">
              <p className="type-footnote font-semibold text-muted-foreground">{nextSessionLabel}</p>
              <p className="mt-1 type-headline">{nextSessionTitle}</p>
              <p className="mt-0.5 type-footnote text-muted-foreground">{nextSessionDetail}</p>
            </div>
          )}

          <div className="mt-auto flex flex-col gap-2 pt-1">
            <Button type="button" variant="hero" size="lg" className="min-h-12 w-full" onClick={onContinue}>
              Entrenar hoy como extra
            </Button>
            <Button type="button" variant="secondary" size="lg" className="min-h-12 w-full" onClick={onEditPlan}>
              Editar mi plan
            </Button>
            <Button type="button" variant="plain" size="lg" className="min-h-11 w-full" onClick={onKeepRest}>
              Dejar el descanso
            </Button>
          </div>
        </div>
      </DialogContent>
    </Dialog>
  );
};

export default ScheduledRestWarning;
