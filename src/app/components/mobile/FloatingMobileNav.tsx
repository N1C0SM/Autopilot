import { createPortal } from "react-dom";
import type { ComponentType } from "react";
import type { LucideIcon } from "lucide-react";
import { Lock } from "lucide-react";
import { hapticSelection, hapticTap } from "@/shared/lib/native";

export interface FloatingMobileNavItem {
  key: string;
  label: string;
  icon: LucideIcon | ComponentType<{ className?: string; strokeWidth?: number | string }>;
  /** Variante rellena para la pestaña activa (como los SF Symbols «.fill» de iOS). */
  activeIcon?: ComponentType<{ className?: string }>;
  locked?: boolean;
}

interface Props {
  active: string;
  items: FloatingMobileNavItem[];
  label: string;
  onChange: (key: string) => void;
  className: string;
}

/**
 * Barra de pestañas plana, como la de Hevy: a todo el ancho, sobre el fondo, con iconos finos. La elegida, en el color
 * del texto; las demás, en gris. Sin cápsula, cristal ni dorado (`FlatTabBar` en la app).
 */
const FloatingMobileNav = ({ active, items, label, onChange, className }: Props) => (
  createPortal(
    <nav
      className={`${className} fixed z-50 border-t-[0.5px] border-border/60 bg-background md:hidden`}
      style={{
        position: "fixed",
        left: 0,
        right: 0,
        bottom: 0,
        paddingBottom: "env(safe-area-inset-bottom, 0px)",
        // Capa GPU propia: iOS la mantiene clavada durante el scroll inercial
        transform: "translate3d(0,0,0)",
        WebkitTransform: "translate3d(0,0,0)",
        willChange: "transform",
        backfaceVisibility: "hidden",
        touchAction: "manipulation",
      }}
      aria-label={label}
    >
      <ul className="mx-auto flex h-[var(--mobile-nav-height)] max-w-[32.5rem] items-stretch">
        {items.map(({ key, label: itemLabel, icon: Icon, activeIcon: ActiveIcon, locked }) => {
          const isActive = active === key;
          return (
            <li key={key} className="min-w-0 flex-1">
              <button
                type="button"
                onClick={() => {
                  // iOS: cambio de pestaña = pulso de selección; volver a tocar la activa sube arriba del todo.
                  void (isActive ? hapticTap() : hapticSelection());
                  onChange(key);
                }}
                aria-current={isActive ? "page" : undefined}
                aria-label={itemLabel}
                className={`relative flex h-full w-full flex-col items-center justify-center gap-1 px-0.5 transition-[transform,color] duration-150 ease-out active:scale-[0.94] ${
                  isActive ? "text-foreground" : "text-muted-foreground"
                }`}
              >
                <span className="relative flex h-[25px] items-center justify-center">
                  {isActive && ActiveIcon ? <ActiveIcon className="h-6 w-6" /> : <Icon className="h-6 w-6" strokeWidth={1.6} />}
                  {locked && (
                    <Lock className="absolute -bottom-0.5 -right-2 h-3 w-3 rounded-full bg-card p-[1px] text-muted-foreground" />
                  )}
                </span>
                <span className="max-w-full truncate px-0.5 text-[11px] font-medium">
                  {itemLabel}
                </span>
              </button>
            </li>
          );
        })}
      </ul>
    </nav>,
    document.body,
  )
);

export default FloatingMobileNav;
