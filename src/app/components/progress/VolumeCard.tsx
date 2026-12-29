import type { WeekSummary } from "@/shared/lib/workoutMetrics";
import { hapticSelection } from "@/shared/lib/native";
import { groupedInt } from "@/shared/lib/workoutSummaryFormat";

const shortDate = (ymd: string) => {
  const [y, m, d] = ymd.split("-").map(Number);
  return new Date(y, m - 1, d).toLocaleDateString("es-ES", { day: "numeric", month: "short" });
};

/** Volumen de ocho semanas: la cifra de la actual, su cambio y una barra por semana (`VolumeCard` en la app). Sin kilos, los entrenos. */
export function VolumeCard({ weeks, onClick }: { weeks: WeekSummary[]; onClick: () => void }) {
  const byKg = weeks.some((week) => week.volumeKg > 0);
  const values = weeks.map((week) => (byKg ? week.volumeKg : week.sessions));
  if (values.length < 2 || !values.some(Boolean)) return null;
  const top = Math.max(...values), current = values[values.length - 1], previous = values[values.length - 2];
  const change = previous > 0 ? Math.round(((current - previous) / previous) * 100) : null;
  return (
    <button type="button" aria-haspopup="dialog" onClick={() => { void hapticSelection(); onClick(); }} className="surface-card block w-full shrink-0 p-[18px] text-left transition-opacity duration-150 active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
      <span className="block type-footnote text-muted-foreground">{byKg ? "Volumen esta semana" : "Entrenos esta semana"}</span>
      <span className="mt-0.5 flex flex-wrap items-baseline gap-x-2">
        <span className="type-large-title tabular-nums">{groupedInt(current)}{byKg ? " kg" : ""}</span>
        {change !== null && change !== 0 && <span className="type-subhead tabular-nums text-muted-foreground"><span className={change > 0 ? "font-semibold text-success" : "font-semibold"}>{change > 0 ? "↑" : "↓"} {Math.abs(change)} %</span> {change > 0 ? "más" : "menos"} que la anterior</span>}
      </span>
      {/* Una barra por semana: esta, en amarillo; las demás, en gris; sin entrenos, solo la base. */}
      <span aria-hidden="true" className="mt-5 flex h-[112px] items-end gap-2">
        {values.map((value, i) => (
          <span key={weeks[i].weekStart} className={i === values.length - 1 ? "bar-grow flex-1 rounded-[7px] bg-primary" : value ? "bar-grow flex-1 rounded-[7px] bg-foreground/20" : "bar-grow flex-1 rounded-[7px] bg-secondary"}
            style={{ animationDelay: `${i * 35}ms`, height: value ? `${Math.max(10, (value / top) * 100)}%` : 6 }} />
        ))}
      </span>
      <span aria-hidden="true" className="mt-2 flex justify-between type-caption1 text-muted-foreground">
        <span>{shortDate(weeks[0].weekStart)}</span><span>Esta semana</span>
      </span>
    </button>
  );
}
