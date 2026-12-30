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
 * Barra de pestañas en burbuja de cristal, como la de iOS 26 que lleva Hevy (en la app es la del sistema): flota sobre
 * el contenido y una lente se desliza hasta la elegida. Iconos de línea; la elegida, en el acento.
 */
const FloatingMobileNav = ({ active, items, label, onChange, className }: Props) => (
  createPortal(
    <nav
      className={`${className} pointer-events-none fixed z-50 px-5 md:hidden`}
      style={{
        position: "fixed",
        left: 0,
        right: 0,
        bottom: 0,
        paddingBottom: "max(env(safe-area-inset-bottom, 0px), var(--mobile-nav-offset))",
        // Capa GPU propia: iOS la mantiene clavada durante el scroll inercial
        transform: "translate3d(0,0,0)",
        WebkitTransform: "translate3d(0,0,0)",
        willChange: "transform",
        backfaceVisibility: "hidden",
        touchAction: "manipulation",
      }}
      aria-label={label}
    >
      {/* El contenido se apaga antes de llegar a la barra: nunca se lee una línea cortada detrás. */}
      <span aria-hidden="true" className="pointer-events-none absolute inset-x-0 bottom-0 -top-8 -z-10 bg-gradient-to-t from-background from-45% to-transparent" />
      <ul className="tabbar-glass pointer-events-auto relative mx-auto flex h-[var(--mobile-nav-height)] items-stretch rounded-full p-[3px]" style={{ maxWidth: `${items.length * 5.25}rem` }}>
        <li aria-hidden="true" role="presentation" className="pointer-events-none absolute inset-[3px]">
          <span
            className="tabbar-lens block h-full rounded-full transition-transform duration-300 ease-ios motion-reduce:transition-none"
            style={{ width: `${100 / items.length}%`, transform: `translateX(${Math.max(0, items.findIndex((i) => i.key === active)) * 100}%)`, opacity: items.some((i) => i.key === active) ? 1 : 0 }}
          />
        </li>
        {items.map(({ key, label: itemLabel, icon, activeIcon, locked }) => {
          const isActive = active === key;
          // De línea; la elegida, rellena y en el acento.
          const Icon = (isActive && activeIcon) || icon;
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
                className={`relative flex h-full w-full flex-col items-center justify-center gap-0.5 px-0.5 transition-[transform,color] duration-150 ease-out active:scale-[0.94] ${
                  isActive ? "here-ink" : "text-foreground/80"
                }`}
              >
                <span className="relative flex h-[22px] items-center justify-center">
                  <Icon className="h-[21px] w-[21px]" strokeWidth={1.6} />
                  {locked && (
                    <Lock className="absolute -bottom-0.5 -right-2 h-3 w-3 rounded-full bg-card p-[1px] text-muted-foreground" />
                  )}
                </span>
                <span className="max-w-full truncate px-0.5 text-[10px] font-medium leading-3">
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
