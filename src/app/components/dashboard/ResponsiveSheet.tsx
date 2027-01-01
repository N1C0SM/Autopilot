import type { ReactNode } from "react";
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from "@/shared/components/ui/dialog";
import { Drawer, DrawerContent, DrawerDescription, DrawerHeader, DrawerTitle } from "@/shared/components/ui/drawer";
import { useIsMobile } from "@/shared/hooks/use-mobile";
import { cn } from "@/shared/lib/utils";

interface Props {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  title: string;
  description?: string;
  /** Ancho en escritorio. */
  desktopClassName?: string;
  children: ReactNode;
  footer?: ReactNode;
  /** En el móvil, como la app: sin título (solo para lectores de pantalla). */
  hideTitle?: boolean;
  /** En el móvil, la barra de iOS: «Cerrar» a la izquierda y el título pequeño centrado. */
  bar?: boolean;
  /** A la derecha de la barra; en escritorio, bajo el título. */
  action?: { label: string; onClick: () => void };
}

/** Móvil: hoja inferior casi a pantalla completa, pensada para el pulgar. Web: ventana amplia. */
const ResponsiveSheet = ({ open, onOpenChange, title, description, desktopClassName, children, footer, hideTitle = false, bar = false, action }: Props) => {
  const mobile = useIsMobile();

  if (mobile) {
    return (
      <Drawer open={open} onOpenChange={onOpenChange} repositionInputs={false}>
        <DrawerContent className="flex h-[94dvh] flex-col">
          <DrawerHeader className={cn("px-5 pb-2 pt-3 text-left", hideTitle && "p-0 pt-3", bar && "relative flex h-14 items-center justify-center p-0")}>
            {bar && <button type="button" onClick={() => onOpenChange(false)} className="absolute left-4 flex h-11 items-center rounded-full px-4 type-body tabbar-glass transition-opacity active:opacity-60">Cerrar</button>}
            {bar && action && <button type="button" onClick={action.onClick} className="absolute right-4 flex h-11 items-center rounded-full px-4 type-body tabbar-glass transition-opacity active:opacity-60">{action.label}</button>}
            <DrawerTitle className={hideTitle ? "sr-only" : bar ? "max-w-[calc(100%-13rem)] truncate type-headline" : "text-left type-title1"}>{title}</DrawerTitle>
            {description && <DrawerDescription>{description}</DrawerDescription>}
          </DrawerHeader>
          <div className={cn("flex min-h-0 flex-1 flex-col", hideTitle || bar ? "px-4" : "px-5")}>{children}</div>
          {footer && (
            <div className="border-t border-border/60 bg-background/80 px-5 pt-3 backdrop-blur-xl" style={{ paddingBottom: "max(env(safe-area-inset-bottom), 12px)" }}>
              {footer}
            </div>
          )}
        </DrawerContent>
      </Drawer>
    );
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className={cn("flex max-h-[88dvh] flex-col gap-4", desktopClassName ?? "sm:max-w-lg")}>
        <DialogHeader>
          <DialogTitle className="text-left type-title1">{title}</DialogTitle>
          {description && <DialogDescription>{description}</DialogDescription>}
          {action && <button type="button" onClick={action.onClick} className="self-start type-subhead font-semibold transition-opacity active:opacity-60">{action.label}</button>}
        </DialogHeader>
        <div className="flex min-h-0 flex-1 flex-col">{children}</div>
        {footer && <div className="border-t border-border/60 pt-4">{footer}</div>}
      </DialogContent>
    </Dialog>
  );
};

export default ResponsiveSheet;
