import { Check, Link2, Unlink2, X } from "lucide-react";
import { Drawer, DrawerContent, DrawerDescription, DrawerHeader, DrawerTitle } from "@/shared/components/ui/drawer";
import { SET_KINDS, type WorkoutSetKind } from "@/shared/lib/workoutSet";
import { cn } from "@/shared/lib/utils";

/** Color de la letra de cada tipo de serie, macizo (igual que `SetKind.color` en la app): crema, oliva y piedra. */
// eslint-disable-next-line react-refresh/only-export-components
export const SET_KIND_TONE: Record<WorkoutSetKind, string> = {
  warmup: "bg-foreground text-background",
  normal: "",
  failure: "bg-[hsl(var(--brand))] text-black",
  drop: "bg-[hsl(var(--drop))] text-black",
};

interface Props {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  current: WorkoutSetKind | null;
  /** El ejercicio ya va en superserie con el siguiente. */
  linked?: boolean;
  /** Nombre del siguiente ejercicio; sin él no se ofrece la superserie. */
  next?: string | null;
  /** Con una sola serie no hay nada que eliminar. */
  canRemove?: boolean;
  /** `null` quita la serie. */
  onPick: (kind: WorkoutSetKind | null) => void;
  onSuperset: () => void;
}

/** Hoja «Tipo de serie»: la misma en el entreno y al crear o editar una rutina (`SetTypeSheet` en la app). */
const SetTypeSheet = ({ open, onOpenChange, current, linked = false, next = null, canRemove = true, onPick, onSuperset }: Props) => (
  <Drawer open={open} onOpenChange={onOpenChange}>
    <DrawerContent className="mx-auto max-w-md">
      <DrawerHeader className="px-5 pt-4 text-left">
        <DrawerTitle className="type-title1">Tipo de serie</DrawerTitle>
        <DrawerDescription className="sr-only">Calentamiento, normal, al fallo, dropset o superserie</DrawerDescription>
      </DrawerHeader>
      <div className="flex flex-col pb-[max(1rem,var(--safe-bottom))]">
        {SET_KINDS.map((k) => (
          <button key={k.kind} type="button" aria-pressed={current === k.kind} onClick={() => onPick(k.kind)}
            className="flex min-h-[58px] items-center gap-3.5 px-5 text-left active:bg-secondary/60">
            <span aria-hidden="true" className={cn("flex h-[34px] w-[34px] shrink-0 items-center justify-center rounded-full type-headline", SET_KIND_TONE[k.kind] || "bg-secondary text-foreground")}>{k.letter}</span>
            <span className="min-w-0 flex-1">
              <span className="block type-body font-semibold text-foreground">{k.title}</span>
              <span className="block type-footnote text-muted-foreground">{k.detail}</span>
            </span>
            {current === k.kind && <Check aria-hidden="true" className="size-5 text-[hsl(var(--brand))]" strokeWidth={3} />}
          </button>
        ))}
        {(linked || next) && (
          <>
            <div aria-hidden="true" className="mx-5 h-px bg-border" />
            <button type="button" aria-pressed={linked} onClick={onSuperset} className="flex min-h-[58px] items-center gap-3.5 px-5 text-left active:bg-secondary/60">
              <span aria-hidden="true" className={cn("flex h-[34px] w-[34px] shrink-0 items-center justify-center rounded-full", linked ? "bg-[hsl(var(--brand))] text-black" : "bg-secondary text-foreground")}>
                {linked ? <Unlink2 className="h-4 w-4" /> : <Link2 className="h-4 w-4" />}
              </span>
              <span className="min-w-0 flex-1">
                <span className="block type-body font-semibold text-foreground">{linked ? "Quitar de la superserie" : "Superserie"}</span>
                <span className="block type-footnote text-muted-foreground">{linked ? "Vuelve a ir por separado." : `Con ${next}: sin descanso entre los dos.`}</span>
              </span>
            </button>
          </>
        )}
        {canRemove && (
          <button type="button" onClick={() => onPick(null)} className="flex min-h-[58px] items-center gap-3.5 px-5 text-left text-destructive active:bg-secondary/60">
            <span aria-hidden="true" className="flex h-[34px] w-[34px] items-center justify-center rounded-full bg-destructive text-white"><X className="size-4" strokeWidth={2.5} /></span>
            <span className="type-body font-semibold">Eliminar serie</span>
          </button>
        )}
      </div>
    </DrawerContent>
  </Drawer>
);

export default SetTypeSheet;
