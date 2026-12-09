import { createPortal } from "react-dom";
import type { ComponentType } from "react";
import type { LucideIcon } from "lucide-react";
import { Lock } from "lucide-react";
import { motion } from "framer-motion";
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
  layoutId: string;
  onChange: (key: string) => void;
  className: string;
}

// Barra de pestañas flotante de iOS: cápsula de material, la pestaña activa lleva
// el tinte y una cápsula de realce que se desliza entre pestañas.
const FloatingMobileNav = ({ active, items, label, layoutId, onChange, className }: Props) => createPortal(
  <nav
    className={`${className} fixed z-50 md:hidden`}
    style={{
      position: "fixed",
      left: 0,
      right: 0,
      bottom: 0,
      paddingBottom: "calc(env(safe-area-inset-bottom, 0px) + 2px)",
      paddingLeft: 20,
      paddingRight: 20,
      // Capa GPU propia: iOS la mantiene clavada durante el scroll inercial
      transform: "translate3d(0,0,0)",
      WebkitTransform: "translate3d(0,0,0)",
      willChange: "transform",
      backfaceVisibility: "hidden",
      touchAction: "manipulation",
    }}
    aria-label={label}
  >
    {/* Rediseño 12-2026 (como `FloatingTabBar` en la app y la barra de iOS 26): una cápsula de cristal que
        flota sobre el contenido; el contenido pasa por debajo, desenfocado. */}
    {/* Borde suave: el contenido se funde en el fondo antes de pasar bajo el cristal. */}
    <div aria-hidden="true" className="pointer-events-none absolute inset-x-0 -top-10 bottom-0 bg-gradient-to-b from-transparent via-background/85 to-background" />
    <ul className="relative mx-auto flex h-[var(--mobile-nav-height)] max-w-[32.5rem] items-stretch rounded-full border border-white/[0.1] bg-[hsl(var(--card)/0.72)] px-1.5 py-1.5 shadow-[0_8px_30px_rgba(0,0,0,0.35)] backdrop-blur-2xl backdrop-saturate-150">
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
                isActive ? "text-foreground" : "text-foreground/70"
              }`}
            >
              {isActive && (
                <motion.span
                  layoutId={layoutId}
                  aria-hidden="true"
                  transition={{ type: "spring", stiffness: 520, damping: 40, mass: 0.8 }}
                  className="tabbar-active absolute inset-y-0 inset-x-2 rounded-[22px]"
                />
              )}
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
