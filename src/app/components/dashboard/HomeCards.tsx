import { useEffect, useMemo, useState } from "react";
import { Apple, ArrowUp, Coffee, Moon, Utensils, type LucideIcon } from "lucide-react";
import { MuscleMapFigure } from "@/app/components/dashboard/MuscleMapFigure";
import { ProgressPanel } from "@/app/components/progress/ProgressPanel";
import { supabase } from "@/shared/integrations/supabase/client";
import { MACRO_COLORS } from "@/shared/lib/macroColors";
import { formatDecimal } from "@/shared/lib/numberFormat";
import { readScreen, writeScreen } from "@/shared/lib/screenCache";
import { cn } from "@/shared/lib/utils";
import { nextLoads } from "@/shared/lib/workoutProgression";
import type { DayPlan } from "@/shared/types/training";
import { groupedInt } from "@/shared/lib/workoutSummaryFormat";


const Ring = ({ size, width, arcs, children }: { size: number; width: number; arcs: { from: number; to: number; color: string }[]; children: React.ReactNode }) => {
  const r = (size - width) / 2, length = 2 * Math.PI * r;
  return (
    <span aria-hidden="true" className="relative flex shrink-0 items-center justify-center" style={{ width: size, height: size }}>
      <svg viewBox={`0 0 ${size} ${size}`} className="absolute inset-0 -rotate-90">
        {arcs.map((arc, i) => (
          <circle key={i} cx={size / 2} cy={size / 2} r={r} fill="none" stroke={arc.color} strokeWidth={width} strokeLinecap="round"
            strokeDasharray={`${Math.max(0.01, arc.to - arc.from) * length} ${length}`} strokeDashoffset={-arc.from * length} />
        ))}
      </svg>
      <span className="relative flex flex-col items-center">{children}</span>
    </span>
  );
};

/** Nutrición de un vistazo (`HomeNutritionCard` en la app): las calorías en un anillo repartido por macros y los gramos de cada uno. */
export function HomeNutritionCard({ kcal, macros, mealsDone, mealCount, offersPlus = false, onClick }: {
  /** Sin Plus, la tarjeta dice qué te falta: las comidas ya hechas. */
  offersPlus?: boolean;
  kcal: number | null; macros?: { protein: number; carbs: number; fats: number } | null; mealsDone: number; mealCount: number; onClick: () => void;
}) {
  const rows: [string, number, number][] = macros ? [["Proteína", macros.protein, 4], ["Hidratos", macros.carbs, 4], ["Grasas", macros.fats, 9]] : [];
  const total = Math.max(1, rows.reduce((sum, [, grams, each]) => sum + grams * each, 0));
  let from = 0;
  const arcs = rows.map(([, grams, each], i) => { const start = from; from += (grams * each) / total; return { from: start + 0.022, to: from - 0.022, color: MACRO_COLORS[i] }; });
  return (
    <ProgressPanel title="Nutrición" detail={mealCount > 0 ? `${mealsDone} de ${mealCount} comidas` : undefined} onClick={onClick}>
      {kcal && rows.length ? (
        <span className="flex items-center gap-[22px]">
          <Ring size={112} width={10} arcs={arcs}>
            <span className="text-[22px] font-bold leading-none tabular-nums">{groupedInt(kcal)}</span>
            <span className="mt-1 type-caption1 text-muted-foreground">kcal</span>
          </Ring>
          <span className="flex min-w-0 flex-1 flex-col gap-[11px]">
            {rows.map(([name, grams], i) => (
              <span key={name} className="flex items-center gap-2">
                <span aria-hidden="true" className="h-[9px] w-[9px] shrink-0 rounded-full" style={{ background: MACRO_COLORS[i] }} />
                <span className="flex-1 type-subhead">{name}</span>
                <span className="type-headline tabular-nums">{groupedInt(grams)} g</span>
              </span>
            ))}
          </span>
        </span>
      ) : (
        <span className="flex items-center gap-[18px]">
          <Ring size={84} width={8} arcs={[0.022, 0.355, 0.688].map((start, i) => ({ from: start, to: start + 0.29, color: MACRO_COLORS[i] }))}>
            <Utensils className="h-6 w-6" strokeWidth={1.75} />
          </Ring>
          <span className="min-w-0 flex-1">
            <span className="block type-headline">Calcula tus macros</span>
            <span className="mt-0.5 block type-subhead text-muted-foreground">Pon tu peso y tendrás las calorías de cada día.</span>
          </span>
        </span>
      )}
      {mealCount > 0 && !offersPlus && (
        <span aria-hidden="true" className="mt-4 flex gap-1.5">
          {Array.from({ length: mealCount }, (_, i) => <span key={i} className={cn("h-1.5 flex-1 rounded-full", i < mealsDone ? "bg-[hsl(var(--brand))]" : "bg-foreground/15")} />)}
        </span>
      )}
      {offersPlus && (
        <span className="sep-t mt-4 flex items-center gap-3 pt-3.5">
          <span className="flex-1 type-subhead text-muted-foreground">Tus comidas del día, ya preparadas</span>
          <span className="type-subhead font-semibold">Ver Plus</span>
        </span>
      )}
    </ProgressPanel>
  );
}

type Last = { score: number; previous: number | null; date: string };
const CACHE = "home-scan";

const ago = (iso: string) => {
  const day = (date: Date) => new Date(date.getFullYear(), date.getMonth(), date.getDate()).getTime();
  const days = Math.round((day(new Date()) - day(new Date(iso))) / 864e5);
  return days <= 0 ? "Hoy" : days === 1 ? "Ayer" : days < 28 ? `Hace ${days} días` : "Toca repetirlo";
};

/** Tu físico según el último escáner (`HomeScanCard` en la app): la nota, cuánto ha cambiado y cuándo fue. Sin escáneres, la invitación. */
export function HomeScanCard({ userId, onClick }: { userId?: string; onClick: () => void }) {
  const [last, setLast] = useState<Last | null>(() => (userId ? readScreen<Last>(userId, CACHE) ?? null : null));
  useEffect(() => {
    if (!userId) return;
    let active = true;
    void supabase.from("scan_history").select("physique, taken_at").eq("user_id", userId).order("taken_at", { ascending: false }).limit(6)
      .then(({ data, error }) => {
        if (!active || error || !data) return;
        const [first, second] = data.filter((row) => row.physique != null);
        const next = first ? { score: Number(first.physique), previous: second ? Number(second.physique) : null, date: first.taken_at } : null;
        setLast(next);
        writeScreen(userId, CACHE, next);
      });
    return () => { active = false; };
  }, [userId]);
  const gain = last?.previous != null ? last.score - last.previous : 0;
  return (
    <ProgressPanel title="Escáner" detail={last ? ago(last.date) : undefined} onClick={onClick}>
      <span className="flex items-center gap-[18px]">
        {last ? (
          <Ring size={84} width={9} arcs={[{ from: 0, to: 1, color: "hsl(var(--foreground) / 0.14)" }, { from: 0, to: Math.min(1, last.score / 10), color: "hsl(var(--brand))" }]}>
            <span className="text-[22px] font-bold leading-none tabular-nums">{formatDecimal(last.score, 1)}</span>
          </Ring>
        ) : (
          <span aria-hidden="true" className="flex h-[104px] shrink-0 gap-1 [&_svg]:h-full [&_svg]:w-auto">
            <MuscleMapFigure side="front" muscles={["Pecho", "Hombros", "Cuádriceps"]} intensityFor={() => "hsl(var(--brand))"} />
            <MuscleMapFigure side="back" muscles={["Espalda", "Glúteos"]} intensityFor={() => "hsl(var(--brand))"} />
          </span>
        )}
        <span className="min-w-0 flex-1">
          <span className="block type-headline">{last ? "Nota de tu físico" : "Escanea tu físico"}</span>
          {gain >= 0.05
            ? <span className="mt-0.5 flex items-center gap-1 type-subhead font-semibold tabular-nums text-[hsl(var(--brand))]"><ArrowUp className="h-3.5 w-3.5" strokeWidth={2.5} aria-hidden="true" />+{formatDecimal(gain, 1)} desde el anterior</span>
            : <span className="mt-0.5 block type-subhead text-muted-foreground">{last ? "Repítelo cada cuatro semanas." : "Con una foto sabes en qué centrarte."}</span>}
        </span>
      </span>
    </ProgressPanel>
  );
}

type LoadRow = { exercise_name: string; logged_at: string; sets_completed: unknown };
/**
 * Recién entrenado, cuánto levantar la próxima vez (`HomeNextCard` en la app). Con Plus, todos; sin Plus, uno de verdad,
 * calculado con lo que acabas de hacer, y a un toque los demás: Plus se entiende porque ya lo has visto funcionar.
 */
export function HomeNextCard({ userId, plans, hasPlus, onPlus, onTrain }: { userId?: string; plans: DayPlan[]; hasPlus: boolean; onPlus?: () => void; onTrain: () => void }) {
  const [rows, setRows] = useState<LoadRow[]>([]);
  useEffect(() => {
    if (!userId) return;
    let active = true;
    void supabase.from("workout_logs").select("exercise_name, logged_at, sets_completed").eq("user_id", userId)
      .gte("logged_at", new Date(Date.now() - 864e5).toISOString()).order("logged_at", { ascending: false }).limit(40)
      .then(({ data }) => { if (active && data) setRows(data as LoadRow[]); });
    return () => { active = false; };
  }, [userId]);
  const loads = useMemo(() => nextLoads(rows, plans.flatMap((plan) => plan.exercises ?? []), 5), [rows, plans]);
  if (!loads.length || (!hasPlus && !onPlus)) return null;
  const shown = hasPlus ? loads : loads.slice(0, 1), hidden = loads.length - shown.length;
  return (
    <ProgressPanel title="La próxima vez" onClick={hasPlus ? onTrain : onPlus as () => void}>
      <span className="flex flex-col gap-3">
        {shown.map((load) => (
          <span key={load.name} className="flex items-baseline justify-between gap-3">
            <span className="min-w-0 truncate type-body">{load.name}</span>
            <span className="flex shrink-0 items-center gap-1.5 type-headline tabular-nums">
              {load.raises && <ArrowUp aria-label="Sube" className="h-4 w-4 text-[hsl(var(--brand))]" strokeWidth={2.75} />}{load.text}
            </span>
          </span>
        ))}
      </span>
      {!hasPlus && (
        <span className="sep-t mt-4 flex items-center gap-3 pt-3.5">
          <span className="flex-1 type-subhead text-muted-foreground">{hidden > 0 ? `Y ${hidden === 1 ? "otro ejercicio" : `otros ${hidden} ejercicios`} de hoy` : "Calculado en cada entreno"}</span>
          <span className="type-subhead font-semibold">Ver Plus</span>
        </span>
      )}
    </ProgressPanel>
  );
}
