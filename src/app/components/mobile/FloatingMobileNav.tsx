import { createPortal } from "react-dom";
import type { ComponentType } from "react";
import type { LucideIcon } from "lucide-react";
import { Lock } from "lucide-react";
import { hapticSelection, hapticTap } from "@/shared/lib/native";

export interface FloatingMobileNavItem {
  key: string;
  label: string;
  icon: LucideIcon | ComponentType<{ className?: string; strokeWidth?: number }>;
  /** Variante rellena para la pestaña activa (como los SF Symbols «.fill» de iOS). */
  activeIcon?: ComponentType<{ className?: string }>;
  locked?: boolean;
}

interface Props {
  active: string;
  items: FloatingMobileNavItem[];
  label: string;
  layoutId: string;
  onChange: (key: string) => void;
  className: string;
}

// Barra de pestañas flotante de iOS: cápsula de material, la pestaña activa lleva
// el tinte y una cápsula de realce que se desliza entre pestañas.
const FloatingMobileNav = ({ active, items, label, layoutId, onChange, className }: Props) => createPortal(
  <nav
    // Fondo sólido alrededor y por debajo de la tarjeta: nunca asoma contenido por debajo ni a los lados.
    className={`${className} fixed z-50 bg-background pt-1.5 md:hidden`}
    style={{
      position: "fixed",
      left: 0,
      right: 0,
      bottom: 0,
      paddingBottom: "calc(env(safe-area-inset-bottom, 0px) + 4px)",
      paddingLeft: 12,
      paddingRight: 12,
      // Capa GPU propia: iOS la mantiene clavada durante el scroll inercial
      transform: "translate3d(0,0,0)",
      WebkitTransform: "translate3d(0,0,0)",
      willChange: "transform",
      backfaceVisibility: "hidden",
      touchAction: "manipulation",
    }}
    aria-label={label}
  >
    {/* Rediseño 12-2026: tarjeta flotante, de la familia de las tarjetas y del aviso del entreno, como
        `FloatingTabBar` en la app: esquinas redondeadas como el icono, luz arriba y sombra suave. */}
    <ul className="surface-card relative mx-auto flex h-[var(--mobile-nav-height)] max-w-[30rem] items-stretch rounded-[26px] px-1.5 shadow-[0_6px_18px_rgba(0,0,0,0.18)]">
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
              className={`relative flex h-full w-full flex-col items-center justify-center gap-0.5 px-0.5 transition-transform duration-150 ease-out active:scale-[0.94] ${
                isActive ? "text-primary" : "text-muted-foreground"
              }`}
            >
              <span className="relative z-10 flex h-7 items-center justify-center">
                {isActive && ActiveIcon ? <ActiveIcon className="h-[22px] w-[22px]" /> : <Icon className="h-[22px] w-[22px]" strokeWidth={1.5} />}
                {locked && (
                  <Lock className="absolute -bottom-0.5 -right-2 h-3 w-3 rounded-full bg-card p-[1px] text-muted-foreground" />
                )}
              </span>
              <span className="relative z-10 max-w-full truncate px-0.5 text-[10.5px] font-medium tracking-[0.01em]">
                {itemLabel}
              </span>
            </button>
          </li>
        );
      })}
    </ul>
  </nav>,
  document.body,
);

export default FloatingMobileNav;
