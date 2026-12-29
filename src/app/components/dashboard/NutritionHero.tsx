import { BRAND_GOLD } from "@/shared/lib/palette";
import { MoreHorizontal, UserRound } from "lucide-react";
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuTrigger } from "@/shared/components/ui/dropdown-menu";
import { hapticTap } from "@/shared/lib/native";
import { groupedInt } from "@/shared/lib/workoutSummaryFormat";

export type NutritionTotals = { kcal: number; protein: number; carbs: number; fats: number };

/** Enteros con punto de miles siempre («2.366 kcal»), como `NumberText.grouped` en la app. */
const fmt = groupedInt;

/** El acento, la tinta y un gris: los tres colores de la app, igual en claro y en oscuro (`splitShades` en la app). */
const SPLIT_SHADES = [BRAND_GOLD, "hsl(var(--foreground) / 0.75)", "hsl(var(--foreground) / 0.25)"];

/** Aviso de los objetivos estimados, al final de la pantalla (el mismo texto en la app). */
export const NUTRITION_ESTIMATE_NOTE = "Estimación según tus datos y objetivo. No sustituye una valoración nutricional individual.";

/** Avance a todo el ancho, como los tramos de «Comidas» en Hoy (`fillBar` en la app). */
const FillBar = ({ percent, className }: { percent: number; className: string }) => (
  <span aria-hidden="true" className={`block overflow-hidden rounded-full bg-secondary ${className}`}>
    <span className="block h-full rounded-full bg-primary transition-[width] duration-500 ease-out motion-reduce:transition-none"
      style={{ width: `${Math.min(100, Math.max(0, percent))}%` }} />
  </span>
);

/**
 * Cabecera de Nutrición: el mismo dibujo que «Comidas» en Hoy y que el plan del escáner. La cifra
 * del día, una barra a todo el ancho y los tres macros en columnas. Con comidas marcables suman lo
 * marcado; sin ellas, la barra reparte la energía del día entre proteína, hidratos y grasas.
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
  const percent = eaten && target.kcal > 0 ? Math.min(100, (eaten.kcal / target.kcal) * 100) : 0;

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
      <p className="mt-4 flex items-baseline gap-1.5">
        <span className="type-figure text-[34px] leading-none tabular-nums">{fmt(eaten ? eaten.kcal : target.kcal)}</span>
        <span className="type-title3 tabular-nums text-muted-foreground">{eaten ? `de ${fmt(target.kcal)} kcal` : "kcal al día"}</span>
      </p>
      {eaten ? (
        <div role="progressbar" aria-label={`${fmt(eaten.kcal)} de ${fmt(target.kcal)} kcal`} aria-valuemin={0} aria-valuemax={100} aria-valuenow={Math.round(percent)} className="mt-3.5">
          <FillBar percent={percent} className="h-2" />
        </div>
      ) : (
        <div role="img" aria-label={`Objetivo de ${fmt(target.kcal)} kcal: ${rows.map((m) => `${fmt(m.value)} g de ${m.label.toLowerCase()}`).join(", ")}`} className="mt-3.5 flex gap-1">
          {rows.map((m, i) => <span key={m.label} className="h-2 rounded-full" style={{ flex: `${m.energy} 1 0%`, background: SPLIT_SHADES[i] }} />)}
        </div>
      )}
      <ul aria-label="Macros del día" className="mt-4 grid grid-cols-3 gap-4">
        {rows.map((m, i) => (
          <li key={m.label} aria-label={eaten
            ? `${m.label}: ${fmt(m.eaten)} de ${fmt(m.value)} gramos`
            : `${m.label}: objetivo diario de ${fmt(m.value)} gramos, ${m.share} % de las calorías`}>
            <span aria-hidden="true" className="block whitespace-nowrap type-title3 tabular-nums">
              {eaten ? <>{fmt(m.eaten)}<span className="type-subhead font-normal text-muted-foreground">/{fmt(m.value)} g</span></> : `${fmt(m.value)} g`}
            </span>
            <span aria-hidden="true" className="mt-1 flex items-center gap-1.5 type-footnote text-muted-foreground">
              {!eaten && <span className="h-[7px] w-[7px] shrink-0 rounded-full" style={{ background: SPLIT_SHADES[i] }} />}
              {m.label}
            </span>
            {eaten && <FillBar percent={m.value > 0 ? (m.eaten / Math.max(1, Math.round(m.value))) * 100 : 0} className="mt-2 h-1" />}
          </li>
        ))}
      </ul>
    </section>
  );
}

/** Al final de la pantalla, el aviso de que es una estimación (`estimateNoteView` en la app). */
export function NutritionEstimateNote() {
  return <p className="px-4 type-footnote text-muted-foreground">{NUTRITION_ESTIMATE_NOTE}</p>;
}

/** Esqueleto con la forma final (cifra, barra y tres columnas) mientras llegan los objetivos, como la app. */
export function NutritionHeroSkeleton() {
  return (
    <div role="status" aria-label="Cargando tus objetivos" className="surface-card p-4">
      <div aria-hidden="true" className="animate-pulse space-y-4 motion-reduce:animate-none">
        <span className="block h-3.5 w-20 rounded-full bg-secondary" />
        <span className="block h-8 w-44 rounded-full bg-secondary" />
        <span className="block h-2 rounded-full bg-secondary" />
        <span className="grid grid-cols-3 gap-4">
          {[0, 1, 2].map((i) => <span key={i} className="block h-8 rounded-chip bg-secondary" />)}
        </span>
      </div>
    </div>
  );
}
