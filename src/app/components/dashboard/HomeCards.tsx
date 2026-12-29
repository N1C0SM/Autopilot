import { useEffect, useState } from "react";
import { Apple, ArrowUp, Coffee, Moon, Utensils, type LucideIcon } from "lucide-react";
import { MuscleMapFigure } from "@/app/components/dashboard/MuscleMapFigure";
import { ProgressPanel } from "@/app/components/progress/ProgressPanel";
import { supabase } from "@/shared/integrations/supabase/client";
import { CREAM_DATA } from "@/shared/lib/macroColors";
import { formatDecimal } from "@/shared/lib/numberFormat";
import { readScreen, writeScreen } from "@/shared/lib/screenCache";
import { cn } from "@/shared/lib/utils";
import { groupedInt } from "@/shared/lib/workoutSummaryFormat";

const MEALS: [string, LucideIcon, string][] = [
  ["Desayuno", Coffee, "rosa"], ["Comida", Utensils, "granate"],
  ["Merienda", Apple, "oliva"], ["Cena", Moon, "cielo"],
];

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
  const arcs = rows.map(([, grams, each], i) => { const start = from; from += (grams * each) / total; return { from: start + 0.022, to: from - 0.022, color: CREAM_DATA[i] }; });
  return (
    <ProgressPanel tone="crema" title="Nutrición" detail={mealCount > 0 ? `${mealsDone} de ${mealCount} comidas` : undefined} onClick={onClick}>
      {kcal && rows.length ? (
        <span className="flex items-center gap-[22px]">
          <Ring size={112} width={10} arcs={arcs}>
            <span className="text-[22px] font-bold leading-none tabular-nums">{groupedInt(kcal)}</span>
            <span className="mt-1 type-caption1 text-muted-foreground">kcal</span>
          </Ring>
          <span className="flex min-w-0 flex-1 flex-col gap-[11px]">
            {rows.map(([name, grams], i) => (
              <span key={name} className="flex items-center gap-2">
                <span aria-hidden="true" className="h-[9px] w-[9px] shrink-0 rounded-full" style={{ background: CREAM_DATA[i] }} />
                <span className="flex-1 type-subhead">{name}</span>
                <span className="type-headline tabular-nums">{groupedInt(grams)} g</span>
              </span>
            ))}
          </span>
        </span>
      ) : (
        <span className="flex items-center gap-[18px]">
          <Ring size={84} width={8} arcs={[0.022, 0.355, 0.688].map((start, i) => ({ from: start, to: start + 0.29, color: CREAM_DATA[i] }))}>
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
          {Array.from({ length: mealCount }, (_, i) => <span key={i} className={cn("h-1.5 flex-1 rounded-full", i < mealsDone ? "bg-[hsl(var(--tone-oliva-a))]" : "bg-foreground/15")} />)}
        </span>
      )}
      {offersPlus && (
        <span className="mt-4 block rounded-[16px] bg-white/55 p-3.5">
          <span className="grid grid-cols-4">
            {MEALS.map(([name, Icon, tone]) => (
              <span key={name} className="flex flex-col items-center gap-1.5">
                <span aria-hidden="true" className={cn("flex h-11 w-11 items-center justify-center rounded-full tone", `tone-${tone}`)}><Icon className="h-5 w-5" strokeWidth={2} /></span>
                <span className="type-caption1">{name}</span>
              </span>
            ))}
          </span>
          <span className="mt-3.5 flex items-center gap-2">
            <span className="flex-1 type-subhead font-semibold">Tus comidas del día, ya preparadas</span>
            <span className="flex h-[26px] items-center rounded-[9px] bg-[hsl(var(--tone-granate-a))] px-2.5 type-footnote font-bold text-white">Plus</span>
          </span>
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
    <ProgressPanel tone="cielo" title="Escáner" detail={last ? ago(last.date) : undefined} onClick={onClick}>
      <span className="flex items-center gap-[18px]">
        {last ? (
          <Ring size={84} width={9} arcs={[{ from: 0, to: 1, color: "hsl(var(--foreground) / 0.14)" }, { from: 0, to: Math.min(1, last.score / 10), color: "hsl(var(--tone-granate-a))" }]}>
            <span className="text-[22px] font-bold leading-none tabular-nums">{formatDecimal(last.score, 1)}</span>
          </Ring>
        ) : (
          <span aria-hidden="true" className="flex h-[104px] shrink-0 gap-1 [&_svg]:h-full [&_svg]:w-auto">
            <MuscleMapFigure side="front" muscles={["Pecho", "Hombros", "Cuádriceps"]} intensityFor={() => "hsl(var(--tone-granate-a))"} />
            <MuscleMapFigure side="back" muscles={["Espalda", "Glúteos"]} intensityFor={() => "hsl(var(--tone-granate-a))"} />
          </span>
        )}
        <span className="min-w-0 flex-1">
          <span className="block type-headline">{last ? "Nota de tu físico" : "Escanea tu físico"}</span>
          {gain >= 0.05
            ? <span className="mt-0.5 flex items-center gap-1 type-subhead font-semibold tabular-nums"><ArrowUp className="h-3.5 w-3.5" strokeWidth={2.5} aria-hidden="true" />+{formatDecimal(gain, 1)} desde el anterior</span>
            : <span className="mt-0.5 block type-subhead text-muted-foreground">{last ? "Repítelo cada cuatro semanas." : "Con una foto sabes en qué centrarte."}</span>}
        </span>
      </span>
    </ProgressPanel>
  );
}
