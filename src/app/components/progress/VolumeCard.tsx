import type { WeekSummary } from "@/shared/lib/workoutMetrics";
import { hapticSelection } from "@/shared/lib/native";
import { groupedInt } from "@/shared/lib/workoutSummaryFormat";

const W = 320, H = 116;
const shortDate = (ymd: string) => {
  const [y, m, d] = ymd.split("-").map(Number);
  return new Date(y, m - 1, d).toLocaleDateString("es-ES", { day: "numeric", month: "short" });
};

/** Volumen de ocho semanas: la cifra de la actual, su cambio y la línea (`VolumeCard` en la app). Sin kilos, los entrenos. */
export function VolumeCard({ weeks, onClick }: { weeks: WeekSummary[]; onClick: () => void }) {
  const byKg = weeks.some((week) => week.volumeKg > 0);
  const values = weeks.map((week) => (byKg ? week.volumeKg : week.sessions));
  if (values.length < 2 || !values.some(Boolean)) return null;
  const top = Math.max(...values), current = values[values.length - 1], previous = values[values.length - 2];
  const change = previous > 0 ? Math.round(((current - previous) / previous) * 100) : null;
  const points = values.map((value, i) => [(i * W) / (values.length - 1), H - 6 - (value / top) * (H - 16)] as const);
  const [x, y] = points[points.length - 1];
  return (
    <button type="button" aria-haspopup="dialog" onClick={() => { void hapticSelection(); onClick(); }} className="surface-card block w-full shrink-0 p-[18px] text-left transition-opacity duration-150 active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
      <span className="block type-footnote text-muted-foreground">{byKg ? "Volumen esta semana" : "Entrenos esta semana"}</span>
      <span className="mt-0.5 flex flex-wrap items-baseline gap-x-2">
        <span className="type-large-title tabular-nums">{groupedInt(current)}{byKg ? " kg" : ""}</span>
        {change !== null && change !== 0 && <span className="type-subhead tabular-nums text-muted-foreground"><span className={change > 0 ? "font-semibold text-success" : "font-semibold"}>{change > 0 ? "↑" : "↓"} {Math.abs(change)} %</span> {change > 0 ? "más" : "menos"} que la anterior</span>}
      </span>
      <svg aria-hidden="true" viewBox={`0 0 ${W} ${H}`} className="mt-4 w-full overflow-visible">
        {[10, 50, 90].map((line) => <path key={line} d={`M0 ${line}H${W}`} className="stroke-border" strokeWidth="0.75" />)}
        <path d={`M${points.map((p) => p.map((n) => n.toFixed(1)).join(" ")).join(" L")}`} fill="none" className="stroke-primary" strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round" />
        <circle cx={x} cy={y} r="4.5" className="fill-primary" />
      </svg>
      <span aria-hidden="true" className="mt-2 flex justify-between type-caption1 text-muted-foreground">
        <span>{shortDate(weeks[0].weekStart)}</span><span>{shortDate(weeks[Math.floor(weeks.length / 2)].weekStart)}</span><span>Ahora</span>
      </span>
    </button>
  );
}
