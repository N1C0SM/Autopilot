import type { ComponentType, ReactNode } from "react";
import { ChevronRight } from "lucide-react";
import { hapticSelection } from "@/shared/lib/native";
import { cn } from "@/shared/lib/utils";

/** Tarjeta de Progreso, siempre igual: título, dato a la derecha y su contenido a todo el ancho (`ProgressPanel` en la app). */
export function ProgressPanel({ title, icon: Icon, detail, strong = false, onClick, tone, children }: { /** En bloque de color, con su tinta. */ tone?: "crema" | "cielo" | "granate" | "oliva" | "rosa"; /** El dato es la noticia: en tinta. */ strong?: boolean; title: string; /** Icono de línea, suelto. */ icon?: ComponentType<{ className?: string; strokeWidth?: number | string }>; detail?: string; onClick: () => void; children: ReactNode }) {
  return (
    <button
      type="button"
      onClick={() => { void hapticSelection(); onClick(); }}
      className={cn("surface-card block w-full shrink-0 p-4 text-left transition-opacity duration-150 active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring", tone && `tone tone-${tone}`)}
    >
      <span className="flex items-center gap-3">
        {Icon && <span aria-hidden="true" className="flex h-[26px] w-[26px] shrink-0 items-center justify-center"><Icon className="h-[21px] w-[21px]" strokeWidth={1.75} /></span>}
        <span className="flex-1 type-headline">{title}</span>
        {detail && <span className={cn("tabular-nums", strong ? "type-headline" : "type-subhead text-muted-foreground")}>{detail}</span>}
        <ChevronRight className="h-4 w-4 text-muted-foreground/70" strokeWidth={2.5} aria-hidden="true" />
      </span>
      {children && <span className="mt-4 block">{children}</span>}
    </button>
  );
}

export interface ProgressCircle { id: string; circle: ReactNode; text: string; detail?: string; on?: boolean }

/** Cuatro columnas de círculos con su nombre: logros, niveles y amigos (`ProgressCircles` en la app). */
export function ProgressCircles({ items }: { items: ProgressCircle[] }) {
  return (
    <span className="grid grid-cols-4 gap-2">
      {items.slice(0, 4).map((item) => (
        <span key={item.id} className="flex min-w-0 flex-col items-center gap-2 text-center">
          {item.circle}
          <span className="min-w-0 max-w-full">
            <span className={cn("line-clamp-2 type-footnote", item.on === false && "text-muted-foreground")}>{item.text}</span>
            {item.detail && <span className="block truncate type-footnote text-muted-foreground">{item.detail}</span>}
          </span>
        </span>
      ))}
    </span>
  );
}

/** Ocho semanas en barras a todo el ancho; la actual, en dorado pleno. */
export function WeekBars({ values }: { values: number[] }) {
  const top = Math.max(1, ...values);
  return (
    <span aria-hidden="true" className="mt-4 flex h-[72px] items-end gap-2">
      {values.map((v, i) => (
        <span key={i} className={cn("flex-1 rounded-[6px]", v === 0 ? "bg-secondary" : i === values.length - 1 ? "bg-primary" : "bg-primary/40")} style={{ height: Math.max(6, (v / top) * 72) }} />
      ))}
    </span>
  );
}
