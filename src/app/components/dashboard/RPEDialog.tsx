import { useState } from "react";
import {
  Dialog,
  DialogContent,
  DialogHeader,
  DialogTitle,
  DialogDescription,
} from "@/shared/components/ui/dialog";
import { Button } from "@/shared/components/ui/button";
import { hapticSelection, hapticTap } from "@/shared/lib/native";
import { skipAutoFocusOnTouch } from "@/app/components/user-core/skipAutoFocusOnTouch";
import { groupedInt } from "@/shared/lib/workoutSummaryFormat";
import { cn } from "@/shared/lib/utils";

/** Lo que acaba de hacer en esta sesión: acompaña a la pregunta en vez de preguntarla en el vacío. */
export interface RPESessionSummary {
  sets: number;
  exercises: number;
  volumeKg: number;
}

interface Props {
  open: boolean;
  onConfirm: (rpe: number | null) => void;
  session?: RPESessionSummary | null;
}

const RPE_LABELS: Record<number, string> = {
  1: "Muy fácil",
  2: "Muy fácil",
  3: "Fácil",
  4: "Algo fácil",
  5: "Moderado",
  6: "Algo duro",
  7: "Duro",
  8: "Muy duro",
  9: "Casi al fallo",
  10: "Al fallo total",
};

const SCALE = Array.from({ length: 10 }, (_, i) => i + 1);

const RPEDialog = ({ open, onConfirm, session = null }: Props) => {
  const [rpe, setRpe] = useState(7);

  const choose = (value: number) => {
    if (value === rpe) return;
    void hapticSelection();
    setRpe(value);
  };

  const confirm = (value: number | null) => {
    void hapticTap();
    onConfirm(value);
  };

  return (
    <Dialog open={open}>
      {/* Hay que elegir: valorar o completar sin valorar. Ni tirador ni botón de cerrar. */}
      <DialogContent
        dismissible={false}
        className="gap-6 pt-6 sm:max-w-md [&>button:last-child]:hidden"
        onOpenAutoFocus={skipAutoFocusOnTouch}
        onPointerDownOutside={(e) => e.preventDefault()}
        onEscapeKeyDown={(e) => e.preventDefault()}
      >
        {/* Rediseño 12-2026: como la hoja de la app nativa. Cifra protagonista, lo hecho en la sesión,
            la escala como una regla del 1 al 10 y el consejo con la raya dorada. */}
        <DialogHeader className="px-1 text-left sm:text-left">
          <p className="type-kicker text-muted-foreground">Esfuerzo</p>
          <DialogTitle className="type-large-title [font-size:40px]">¿Cómo de duro fue?</DialogTitle>
          <DialogDescription>Del 1 al 10. Así ajustamos tu próximo plan.</DialogDescription>
        </DialogHeader>

        <div className="px-1">
          <div className="flex items-baseline gap-3" aria-live="polite">
            <p className="text-foreground font-figure text-[96px] font-bold leading-[0.85] tabular-nums">{rpe}</p>
            <p className="type-figure text-[22px] text-foreground">{RPE_LABELS[rpe]}</p>
          </div>
          {session && (
            <p className="mt-2 type-footnote tabular-nums text-muted-foreground">
              {groupedInt(session.sets)} {session.sets === 1 ? "serie" : "series"} · {groupedInt(session.exercises)} {session.exercises === 1 ? "ejercicio" : "ejercicios"}
              {session.volumeKg > 0 ? ` · ${groupedInt(session.volumeKg)} kg` : ""}
            </p>
          )}
        </div>

        <div>
          <div role="radiogroup" aria-label="Esfuerzo percibido" className="grid w-full grid-cols-10 px-1">
            {SCALE.map((value) => {
              const selected = value === rpe;
              return (
                <button
                  key={value}
                  type="button"
                  role="radio"
                  aria-checked={selected}
                  aria-label={`${value}, ${RPE_LABELS[value].toLowerCase()}`}
                  onClick={() => choose(value)}
                  className="flex min-h-16 flex-col items-center justify-end gap-2 rounded-chip px-[3px] transition-opacity active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
                >
                  <span aria-hidden="true" className={cn("w-full transition-[height,background-color] duration-200", selected ? "h-7 bg-primary" : value <= rpe ? "h-[18px] bg-foreground/40" : "h-[18px] bg-foreground/12", "rounded-full")} />
                  <span className={cn("font-figure text-[13px] font-bold tabular-nums", selected ? "text-primary" : "text-muted-foreground")}>{value}</span>
                </button>
              );
            })}
          </div>
          <div className="mt-1 flex justify-between px-1 type-footnote text-muted-foreground" aria-hidden="true">
            <span>Fácil</span>
            <span>Al fallo</span>
          </div>
        </div>

        <div className="flex gap-3.5 px-1">
          <span aria-hidden="true" className="w-[2px] shrink-0 rounded-full bg-primary" />
          <div>
            <p className="type-kicker text-muted-foreground">Apunta a un 7 u 8</p>
            <p className="mt-1 type-subhead text-muted-foreground">Es lo ideal en la mayoría de sesiones. Si llevas tres días seguidos en 9 o 10, tu próximo plan bajará un poco la intensidad.</p>
          </div>
        </div>

        <div className="grid gap-1">
          <Button size="lg" className="w-full" onClick={() => confirm(rpe)}>
            Guardar y completar
          </Button>
          <Button variant="plain" className="w-full text-muted-foreground" onClick={() => confirm(null)}>
            Completar sin valorar
          </Button>
        </div>
      </DialogContent>
    </Dialog>
  );
};

export default RPEDialog;
