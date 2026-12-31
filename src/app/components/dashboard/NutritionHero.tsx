import { Ring } from "@/app/components/dashboard/HomeCards";
import { MACRO_COLORS } from "@/shared/lib/macroColors";
import { MoreHorizontal, UserRound } from "lucide-react";
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuTrigger } from "@/shared/components/ui/dropdown-menu";
import { hapticTap } from "@/shared/lib/native";
import { groupedInt } from "@/shared/lib/workoutSummaryFormat";

export type NutritionTotals = { kcal: number; protein: number; carbs: number; fats: number };

/** Enteros con punto de miles siempre («2.366 kcal»), como `NumberText.grouped` en la app. */
const fmt = groupedInt;

/** Cada macro en su color, el mismo que en Hoy (`splitShades` en la app). */
const SPLIT_SHADES = MACRO_COLORS;

/** Aviso de los objetivos estimados, al final de la pantalla (el mismo texto en la app). */
export const NUTRITION_ESTIMATE_NOTE = "Estimación según tus datos y objetivo. No sustituye una valoración nutricional individual.";

/**
 * Lo primero de Nutrición: el mismo anillo que en Hoy, en grande, repartido entre proteína, hidratos y grasas, y los
 * gramos de cada uno. Con comidas, cada tramo se llena con lo que vas marcando.
 * Igual que `nutritionHero` en la app nativa.
 */
export default function NutritionHero({ target, eaten, onEdit }: {
  /** Sin comidas, «···» con «Actualizar mis datos» va aquí; con ellas, en su tarjeta. */
  onEdit?: () => void;
  target: NutritionTotals;
  /** Lo marcado hoy (estimado con el reparto del plan); null = solo objetivos. */
  eaten?: NutritionTotals | null;
}) {
  const energy = target.protein * 4 + target.carbs * 4 + target.fats * 9;
  const rows = [
    { label: "Proteína", value: target.protein, eaten: eaten?.protein ?? 0, energy: target.protein * 4 },
    { label: "Hidratos", value: target.carbs, eaten: eaten?.carbs ?? 0, energy: target.carbs * 4 },
    { label: "Grasas", value: target.fats, eaten: eaten?.fats ?? 0, energy: target.fats * 9 },
  ].map((m) => ({ ...m, share: energy > 0 ? Math.round((m.energy / energy) * 100) : 0 }));
  const left = eaten ? Math.max(0, Math.round(target.kcal) - eaten.kcal) : null;
  let from = 0;
  const arcs = rows.flatMap((m, i) => {
    const start = from + 0.02, share = energy > 0 ? m.energy / energy : 0;
    from += share;
    const end = Math.max(start, from - 0.02), filled = eaten && m.value > 0 ? start + (end - start) * Math.min(1, m.eaten / m.value) : end;
    const base = { from: start, to: end, color: `color-mix(in srgb, ${SPLIT_SHADES[i]} 26%, transparent)` };
    return eaten ? [base, { from: start, to: filled, color: m.eaten > 0 ? SPLIT_SHADES[i] : "transparent" }] : [{ ...base, color: SPLIT_SHADES[i] }];
  });

  return (
    <section aria-label="Resumen de hoy" className="surface-card p-4">
      <div className="flex items-center gap-2">
        <h2 className="flex-1 type-headline">Calorías</h2>
        {left !== null && <span className="type-subhead tabular-nums text-muted-foreground">{left === 0 ? "Día completo" : `Quedan ${fmt(left)}`}</span>}
        {!eaten && onEdit && (
          <DropdownMenu modal={false}>
            <DropdownMenuTrigger asChild>
              <button type="button" aria-label="Más opciones" onClick={() => void hapticTap()}
                className="-my-3 -mr-3 grid h-11 w-11 shrink-0 place-items-center rounded-full text-muted-foreground transition-colors active:bg-secondary focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
                <MoreHorizontal className="h-5 w-5" aria-hidden="true" />
              </button>
            </DropdownMenuTrigger>
            <DropdownMenuContent align="end">
              <DropdownMenuItem onSelect={() => onEdit()}><UserRound className="h-4 w-4" aria-hidden="true" /> Actualizar mis datos</DropdownMenuItem>
            </DropdownMenuContent>
          </DropdownMenu>
        )}
      </div>
      <div className="mt-4 flex items-center gap-6">
        <div role="img" aria-label={eaten ? `${fmt(eaten.kcal)} de ${fmt(target.kcal)} kcal` : `Objetivo de ${fmt(target.kcal)} kcal al día`}>
          <Ring size={148} width={13} arcs={arcs}>
            <span className="text-[30px] font-bold leading-none tabular-nums">{fmt(eaten && eaten.kcal > 0 ? eaten.kcal : target.kcal)}</span>
            <span className="mt-1.5 type-footnote tabular-nums text-muted-foreground">{eaten && eaten.kcal > 0 ? `de ${fmt(target.kcal)} kcal` : "kcal al día"}</span>
          </Ring>
        </div>
        <ul aria-label="Macros del día" className="flex min-w-0 flex-1 flex-col gap-3.5">
          {rows.map((m, i) => (
            <li key={m.label} aria-label={eaten
              ? `${m.label}: ${fmt(m.eaten)} de ${fmt(m.value)} gramos`
              : `${m.label}: objetivo diario de ${fmt(m.value)} gramos, ${m.share} % de las calorías`}>
              <span aria-hidden="true" className="flex items-center gap-1.5 type-footnote text-muted-foreground">
                <span className="h-2 w-2 shrink-0 rounded-full" style={{ background: SPLIT_SHADES[i] }} />{m.label}
              </span>
              <span aria-hidden="true" className="mt-0.5 block whitespace-nowrap type-title3 tabular-nums">
                {eaten && eaten.kcal > 0 ? <>{fmt(m.eaten)}<span className="type-subhead font-normal text-muted-foreground"> de {fmt(m.value)} g</span></> : `${fmt(m.value)} g`}
              </span>
            </li>
          ))}
        </ul>
      </div>
    </section>
  );
}

/** Al final de la pantalla, el aviso de que es una estimación (`estimateNoteView` en la app). */
export function NutritionEstimateNote() {
  return <p className="px-4 type-footnote text-muted-foreground">{NUTRITION_ESTIMATE_NOTE}</p>;
}

/** Esqueleto con la forma final (anillo y tres cifras) mientras llegan los objetivos, como la app. */
export function NutritionHeroSkeleton() {
  return (
    <div role="status" aria-label="Cargando tus objetivos" className="surface-card p-4">
      <div aria-hidden="true" className="animate-pulse space-y-4 motion-reduce:animate-none">
        <span className="block h-3.5 w-20 rounded-full bg-secondary" />
        <span className="flex items-center gap-6">
          <span className="block h-[148px] w-[148px] shrink-0 rounded-full border-[13px] border-secondary" />
          <span className="flex flex-1 flex-col gap-4">{[0, 1, 2].map((i) => <span key={i} className="block h-8 rounded-chip bg-secondary" />)}</span>
        </span>
      </div>
    </div>
  );
}
