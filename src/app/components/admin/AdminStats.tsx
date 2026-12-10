import type { ReactNode } from "react";
import { cn } from "@/shared/lib/utils";
import type { Profile } from "@/app/pages/Admin";
import { summarizeClientPlans } from "@/shared/lib/adminMetrics";
import { getConsumerPlan } from "@/shared/lib/entitlements";

/** Cifra protagonista sobre negro: etiqueta, número grande y una línea de contexto. */
export function HeroFigure({ label, value, hint }: { label: string; value: ReactNode; hint?: ReactNode }) {
  return (
    <div>
      <p className="type-kicker text-muted-foreground">{label}</p>
      <p className="mt-1 text-foreground font-figure text-[70px] font-bold leading-[0.9] tabular-nums">{value}</p>
      {hint ? <p className="mt-1 type-footnote text-muted-foreground">{hint}</p> : null}
    </div>
  );
}

export interface StatItem {
  label: string;
  value: ReactNode;
  hint?: ReactNode;
}

const FOUR_UP = {
  sm: {
    grid: "grid-cols-2 sm:grid-cols-4",
    cells: ["", "pl-3 sep-l", "max-sm:sep-t sm:pl-3 sm:sep-l", "pl-3 sep-l max-sm:sep-t"],
  },
  "2xl": {
    grid: "grid-cols-2 2xl:grid-cols-4",
    cells: ["", "pl-3 sep-l", "max-2xl:sep-t 2xl:pl-3 2xl:sep-l", "pl-3 sep-l max-2xl:sep-t"],
  },
} as const;

/** Fila de cifras al estilo Salud: sin cajas, separadas por líneas finas. */
export function StatRow({
  items,
  className,
  fourUpAt = "sm",
}: {
  items: StatItem[];
  className?: string;
  fourUpAt?: keyof typeof FOUR_UP;
}) {
  const four = items.length === 4;
  return (
    <dl className={cn("grid sep-t sep-b", four ? FOUR_UP[fourUpAt].grid : "grid-cols-3", className)}>
      {items.map((item, index) => (
        <div
          key={item.label}
          className={cn(
            "flex min-w-0 flex-col py-3 pr-3",
            four ? FOUR_UP[fourUpAt].cells[index] : index > 0 && "pl-3 sep-l",
          )}
        >
          <dt className="type-kicker text-muted-foreground">{item.label}</dt>
          <dd className="mt-1 whitespace-nowrap type-figure text-[27px] tabular-nums">{item.value}</dd>
          {item.hint ? <dd className="type-footnote text-muted-foreground">{item.hint}</dd> : null}
        </div>
      ))}
    </dl>
  );
}

function MetricCard({ label, value, hint }: { label: string; value: ReactNode; hint?: ReactNode }) {
  return (
    <div className="surface-card min-w-[10rem] flex-1 rounded-[20px] p-4">
      <p className="type-footnote font-semibold text-muted-foreground">{label}</p>
      <p className="mt-2 type-title1 tabular-nums leading-none text-foreground">{value}</p>
      {hint ? <p className="mt-1.5 type-caption1 text-muted-foreground">{hint}</p> : null}
    </div>
  );
}

interface Props {
  users: Profile[];
  exerciseCount?: number | null;
  roadmapCount?: number | null;
}

const AdminStats = ({ users, exerciseCount = null, roadmapCount = null }: Props) => {
  const { estimatedMonthly } = summarizeClientPlans(users);
  const freeClients = users.filter((u) => getConsumerPlan(u) === "free").length;

  return (
    <section aria-label="Resumen">
      <div className="flex flex-wrap gap-3">
        <MetricCard label="Estimación mensual" value={`${estimatedMonthly.toLocaleString("es-ES")} €`} hint="Este mes" />
        <MetricCard label="Clientes normales" value={freeClients} hint="Gratis" />
        <MetricCard label="Ejercicios" value={exerciseCount ?? "—"} hint="En biblioteca" />
        <MetricCard label="Roadmap" value={roadmapCount ?? "—"} hint="Tareas" />
      </div>
    </section>
  );
};

export default AdminStats;
