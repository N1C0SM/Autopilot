import { useState } from "react";
import { ChevronRight, ListChecks, Play, Plus, SlidersHorizontal, UtensilsCrossed, type LucideIcon } from "lucide-react";
import { Dialog, DialogContent, DialogDescription, DialogTitle } from "@/shared/components/ui/dialog";
import { Drawer, DrawerContent, DrawerDescription, DrawerTitle } from "@/shared/components/ui/drawer";
import { useIsMobile } from "@/shared/hooks/use-mobile";
import { hapticSelection, hapticTap } from "@/shared/lib/native";
import { cn } from "@/shared/lib/utils";

export interface HomeQuickActions {
  /** «Entreno vacío»: eliges los ejercicios y empiezas, sin rutina. */
  onEmptyWorkout: () => void;
  /** «Nueva rutina»: crea una rutina propia (también sin plan todavía). */
  onNewRoutine: () => void;
  /** «Mis rutinas»: abre Entrenar con «Mis rutinas» arriba. */
  onOpenRoutines: () => void;
  /** «Editar plan»: el editor de la rutina. */
  onEditPlan: () => void;
  /** «Nutrición»: abre la sección de nutrición. */
  onNutrition: () => void;
}

type Icon = LucideIcon;

/**
 * El «+» de la cabecera de Hoy (junto a la campana): la entrada discreta a Entrenar. Rediseño 12-2026,
 * igual que `HomeQuickMenu` en la app: una hoja con «¿Qué hacemos?» y cuatro tarjetas con su icono en
 * la tesela (dorada la principal, como el icono de la app), en el mismo orden.
 */
const HomeQuickMenu = ({ onEmptyWorkout, onNewRoutine, onOpenRoutines, onEditPlan, onNutrition }: HomeQuickActions) => {
  const [open, setOpen] = useState(false);
  const mobile = useIsMobile();
  const run = (action: () => void) => {
    void hapticTap();
    setOpen(false);
    // La hoja se cierra antes de abrir la siguiente.
    window.setTimeout(action, 250);
  };
  const items: { label: string; detail: string; icon: Icon; action: () => void; gold?: boolean }[] = [
    { label: "Entreno vacío", detail: "Empieza ya y elige los ejercicios sobre la marcha", icon: Play, action: onEmptyWorkout, gold: true },
    { label: "Nueva rutina", detail: "Crea una sesión para tu semana", icon: Plus, action: onNewRoutine },
    { label: "Mis rutinas", detail: "Las que has guardado", icon: ListChecks, action: onOpenRoutines },
    { label: "Editar plan", detail: "Ejercicios, series y descansos de cada día", icon: SlidersHorizontal, action: onEditPlan },
    { label: "Nutrición", detail: "Tus macros y comidas del día", icon: UtensilsCrossed, action: onNutrition },
  ];
  const body = (
    <div className="flex flex-col gap-2.5">
      <div className="mb-2">
        <p className="type-kicker text-muted-foreground">Entrenar</p>
        <QuickTitle mobile={mobile} />
        <QuickDescription mobile={mobile} />
      </div>
      {items.map(({ label, detail, icon: ItemIcon, action, gold }) => (
        <button
          key={label}
          type="button"
          onClick={() => run(action)}
          className="surface-card flex min-h-[72px] w-full items-center gap-3.5 rounded-card px-3.5 text-left transition-transform duration-150 active:scale-[0.98] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
        >
          <span aria-hidden="true" className={cn("flex h-10 w-10 shrink-0 items-center justify-center rounded-full", gold ? "bg-primary text-primary-foreground" : "bg-secondary text-foreground")}>
            <ItemIcon className="h-[18px] w-[18px]" strokeWidth={2.25} fill={ItemIcon === Play ? "currentColor" : undefined} />
          </span>
          <span className="min-w-0 flex-1">
            <span className="block type-headline">{label}</span>
            <span className="line-clamp-2 block type-footnote text-muted-foreground">{detail}</span>
          </span>
          <ChevronRight aria-hidden="true" className="h-4 w-4 shrink-0 text-muted-foreground" strokeWidth={2.25} />
        </button>
      ))}
    </div>
  );
  return (
    <>
      <button
        type="button"
        aria-label="Entrenar y rutinas"
        aria-haspopup="dialog"
        onClick={() => { void hapticSelection(); setOpen(true); }}
        className="flex h-11 w-11 shrink-0 items-center justify-center rounded-full text-foreground transition-opacity active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
      >
        <Plus className="h-[22px] w-[22px]" strokeWidth={2} aria-hidden="true" />
      </button>
      {mobile ? (
        <Drawer open={open} onOpenChange={setOpen}>
          <DrawerContent className="px-4 pt-5" style={{ paddingBottom: "max(env(safe-area-inset-bottom), 20px)" }}>{body}</DrawerContent>
        </Drawer>
      ) : (
        <Dialog open={open} onOpenChange={setOpen}>
          <DialogContent className="sm:max-w-md">{body}</DialogContent>
        </Dialog>
      )}
    </>
  );
};

const QuickTitle = ({ mobile }: { mobile: boolean }) => {
  const Title = mobile ? DrawerTitle : DialogTitle;
  return <Title className="mt-1 text-left type-title1">¿Qué hacemos?</Title>;
};
const QuickDescription = ({ mobile }: { mobile: boolean }) => {
  const Desc = mobile ? DrawerDescription : DialogDescription;
  return <Desc className="sr-only">Entreno vacío, nueva rutina, mis rutinas y editar plan</Desc>;
};

export default HomeQuickMenu;
