import { ChevronRight } from "lucide-react";
import { cn } from "@/shared/lib/utils";
import { hapticSelection } from "@/shared/lib/native";

/**
 * La fila de datos de Progreso: siempre nombre, cifra y, a la derecha, sus barras. Una sola forma para
 * todo, sin iconos ni teselas (como `ProgressRow` en la app).
 */
export function ProgressRow({ title, value, unit, bars, onClick }: { title: string; value: string; unit?: string; bars?: number[]; onClick?: () => void }) {
  const top = Math.max(1, ...(bars ?? []));
  const body = (
    <>
      <span className="min-w-0 flex-1">
        <span className="block type-subhead text-muted-foreground">{title}</span>
        <span className="mt-1 flex items-baseline gap-1.5">
          <span className="whitespace-nowrap type-figure text-[24px] leading-none tabular-nums">{value}</span>
          {unit && <span className="min-w-0 truncate type-subhead text-muted-foreground">{unit}</span>}
        </span>
      </span>
      {bars && (
        <span aria-hidden="true" className="flex h-[30px] w-[84px] shrink-0 items-end justify-between">
          {bars.map((v, i) => (
            <span key={i} className={cn("w-1.5 rounded-[1.5px]", v === 0 ? "bg-secondary" : i === bars.length - 1 ? "bg-primary" : "bg-primary/50")} style={{ height: Math.max(3, (v / top) * 30) }} />
          ))}
        </span>
      )}
      <ChevronRight className={cn("h-4 w-4 shrink-0 text-muted-foreground/70", !onClick && "invisible")} strokeWidth={2.5} aria-hidden="true" />
    </>
  );
  const className = "flex min-h-[76px] w-full items-center gap-3.5 py-3.5 text-left [&:not(:first-child)]:sep-t";
  return onClick
    ? <button type="button" onClick={() => { void hapticSelection(); onClick(); }} className={cn(className, "transition-opacity duration-150 active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring")}>{body}</button>
    : <div className={className}>{body}</div>;
}
