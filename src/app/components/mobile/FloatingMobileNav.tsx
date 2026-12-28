import { createPortal } from "react-dom";
import { useEffect, useState, type ComponentType } from "react";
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
 * Barra de pestañas flotante de iOS (Liquid Glass, iOS 26): cápsula de cristal translúcida que se
 * contrae al bajar por el contenido y vuelve al subir o al llegar arriba (solo quedan los iconos).
 * La pestaña activa se tiñe en dorado con una lente de vidrio sutil; las demás, en gris.
 */
const FloatingMobileNav = ({ active, items, label, onChange, className }: Props) => {
  // La barra se contrae al bajar y se expande al subir (o al llegar arriba), como la de iOS 26.
  const [compact, setCompact] = useState(false);
  useEffect(() => {
    // Sirve para cualquier contenedor que haga scroll (la app usa paneles con overflow, no el body).
    const last = new WeakMap<EventTarget, number>();
    const onScroll = (event: Event) => {
      const target = event.target as HTMLElement | Document;
      const top = target === document ? window.scrollY : (target as HTMLElement).scrollTop ?? 0;
      const prev = last.get(event.target) ?? top;
      last.set(event.target, top);
      if (top < 24) setCompact(false);
      else if (top > prev + 8) setCompact(true);
      else if (top < prev - 8) setCompact(false);
    };
    window.addEventListener("scroll", onScroll, { capture: true, passive: true });
    return () => window.removeEventListener("scroll", onScroll, { capture: true });
  }, []);

  return createPortal(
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
      {/* El contenido se atenúa antes de pasar bajo el cristal, lo justo para que el vidrio tenga qué desenfocar. */}
      <div aria-hidden="true" className="pointer-events-none absolute inset-x-0 -top-10 bottom-0 bg-gradient-to-b from-transparent via-background/40 to-background/75" />
      <ul className={`relative mx-auto flex max-w-[32.5rem] items-stretch rounded-full border border-white/[0.1] bg-[hsl(var(--card)/0.38)] px-1.5 py-1.5 shadow-[inset_0_1px_0_rgba(255,255,255,0.28),0_8px_30px_rgba(0,0,0,0.35)] backdrop-blur-2xl backdrop-saturate-150 transition-[height] duration-300 ease-out ${compact ? "h-12" : "h-[var(--mobile-nav-height)]"}`}>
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
                  isActive ? "text-primary" : "text-muted-foreground"
                }`}
              >
                {isActive && (
                  // La lente de vidrio de iOS 26: apenas más clara que la barra, sin dorado.
                  <span aria-hidden="true" className="tabbar-lens absolute inset-x-2 inset-y-1 rounded-full" />
                )}
                <span className="relative flex h-8 items-center justify-center">
                  {isActive && ActiveIcon ? <ActiveIcon className="h-6 w-6" /> : <Icon className="h-6 w-6" strokeWidth={1.6} />}
                  {locked && (
                    <Lock className="absolute -bottom-0.5 -right-2 h-3 w-3 rounded-full bg-card p-[1px] text-muted-foreground" />
                  )}
                </span>
                {/* Al contraerse, la etiqueta se pliega: solo quedan los iconos, como en iOS 26. */}
                <span className={`relative max-w-full overflow-hidden truncate px-0.5 ${items.length > 4 ? "text-[11px]" : "text-[12px]"} transition-all duration-300 ease-out ${compact ? "h-0 opacity-0" : "h-[15px] opacity-100"} ${isActive ? "font-semibold" : "font-medium"}`}>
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
};

export default FloatingMobileNav;
