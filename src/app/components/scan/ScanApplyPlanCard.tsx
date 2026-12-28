import type { ComponentType } from "react";
import { Dumbbell, LockKeyhole, Utensils } from "lucide-react";
import type { CalculatedMacros } from "@/shared/lib/nutritionMacros";
import { groupedInt } from "@/shared/lib/workoutSummaryFormat";
import { Button } from "@/shared/components/ui/button";
import { IconTile } from "@/shared/components/ui/icon-tile";
import { formatDecimal } from "@/shared/lib/numberFormat";
import { hapticTap } from "@/shared/lib/native";
import { isIOSNative } from "@/shared/lib/platform";
import { parseScanProtocol, type ScanProtocolInput } from "@/shared/lib/scanApply";
import { signedKcal } from "@/shared/lib/scanResultFormat";

function PlanRow({
  icon,
  title,
  value,
  detail,
}: {
  icon: ComponentType<{ className?: string; strokeWidth?: number | string }>;
  title: string;
  value?: string;
  detail: string;
}) {
  return (
    <div className="flex items-start gap-3">
      <IconTile icon={icon} />
      <div className="min-w-0 flex-1">
        <div className="flex items-baseline justify-between gap-3">
          <p className="type-headline">{title}</p>
          {value && <p className="min-w-0 truncate text-right type-subhead tabular-nums text-muted-foreground">{value}</p>}
        </div>
        <p className="mt-0.5 type-footnote text-muted-foreground">{detail}</p>
      </div>
    </div>
  );
}

/**
 * «Aplicar el scan a mi plan»: la rutina y la nutrición que propone el análisis,
 * en una sola tarjeta sin borde. Plus puede aplicarlo; Free ve la misma opción
 * bloqueada hasta tener Plus — nunca desaparece, para que sepa qué se está
 * perdiendo y pueda decidir.
 */
export default function ScanApplyPlanCard({
  protocol,
  priorities = [],
  canApply,
  hasChanges,
  canUpgrade = true,
  plusName = "Plus",
  onApply,
  onUpgrade,
  objectiveName,
  targets,
}: {
  /** Calorías y macros que quedarán al aplicarlo (`scanMacroTargets`). */
  targets?: CalculatedMacros | null;
  /** Con un físico objetivo, el plan se presenta como el camino hacia él. */
  objectiveName?: string | null;
  protocol?: ScanProtocolInput | null;
  /** Grupos atrasados que el scan priorizaría en la rutina. */
  priorities?: string[];
  /** Plus o admin: puede aplicar el scan. */
  canApply: boolean;
  /** El scan propone algo nuevo para este usuario. */
  hasChanges: boolean;
  /** Hay un plan de pago publicado al que se puede ir (si no, no se vende nada). */
  canUpgrade?: boolean;
  plusName?: string;
  onApply: () => void;
  onUpgrade: () => void;
}) {
  const parsed = parseScanProtocol(protocol);
  const keyLifts = parsed?.keyLifts ?? [];
  const proteinPerKg = parsed?.proteinPerKg;
  const calorieAdjustment = parsed?.calorieAdjustmentKcal;

  // La semana no se toca: los días los eligió el usuario. El scan cambia el
  // enfoque de la rutina (grupos atrasados y ejercicios clave) y la nutrición.
  const priorityText = priorities.slice(0, 2).map((m) => m.toLowerCase()).join(" y ");
  // Dos frases, como `routineLines` en la app: qué grupos suben y con qué ejercicios.
  const routineLines = [
    ...(priorityText ? [`Más volumen para ${priorityText}.`] : []),
    ...(keyLifts.length ? [`Clave: ${keyLifts.slice(0, 3).join(", ")}.`] : []),
  ];
  const routineDetail = routineLines.length
    ? routineLines.join(" ")
    : canApply
        ? "Se recalcula con tu objetivo y tu semana."
        : "Tu rutina se ajusta a lo que ve el análisis.";

  // «−300 kcal/día» con el signo menos tipográfico y punto de miles (`signedKcal`, como el resultado).
  const calorieValue = calorieAdjustment === undefined ? undefined : `${signedKcal(calorieAdjustment)}/día`;
  const nutritionValue = calorieValue
    ?? (proteinPerKg !== undefined ? `${formatDecimal(proteinPerKg, 1)} g/kg` : "A tu medida");
  const nutritionDetail = proteinPerKg !== undefined && calorieValue !== undefined
    ? `${formatDecimal(proteinPerKg, 1)} g de proteína por kg · macros y comidas recalculados.`
    : proteinPerKg !== undefined
      ? "Proteína diaria por kilo de peso · macros y comidas recalculados."
      : calorieValue !== undefined
        ? "Ajuste diario sobre tu mantenimiento · macros y comidas recalculados."
        : "Macros y comidas calculados para tu objetivo.";

  const iosNative = isIOSNative();
  // En iOS no se venden bienes digitales y, si el admin ocultó los planes de pago,
  // tampoco hay nada que ofrecer: en ambos casos se avisa sin CTA comercial.
  const sellUpgrade = canUpgrade && !iosNative;

  return (
    <section aria-labelledby="scan-apply-title" className="overflow-hidden rounded-card bg-card p-4 sm:p-5">
      <header className="flex items-start gap-3">
        <div className="min-w-0 flex-1">
          <h3 id="scan-apply-title" className="type-headline">{objectiveName ? `Tu plan para llegar a ${objectiveName}` : "Tu plan recomendado"}</h3>
          <p className="mt-0.5 type-footnote text-muted-foreground">
            {!canApply
              ? "Lleva a tu plan la rutina y la nutrición que recomienda este scan."
              : "Según lo que ha visto el escáner."}
          </p>
        </div>
        {!canApply && (
          <span
            aria-hidden="true"
            className="flex shrink-0 items-center gap-1 rounded-chip bg-primary/15 px-2.5 py-1 type-footnote font-semibold text-primary"
          >
            <LockKeyhole className="size-3.5" strokeWidth={2.5} />
            {plusName}
          </span>
        )}
      </header>

      <div className="mt-4 space-y-4">
        <PlanRow icon={Dumbbell} title="Rutina" detail={routineDetail} />
        {targets ? (
          <div className="border-t border-border/60 pt-4">
            <p className="flex items-baseline gap-1.5">
              <span className="type-figure text-[34px] leading-none tabular-nums">{groupedInt(targets.calories)}</span>
              <span className="type-title3 text-muted-foreground">kcal al día</span>
            </p>
            <dl className="mt-3 grid grid-cols-3 gap-3">
              {([["Proteína", targets.protein], ["Hidratos", targets.carbs], ["Grasas", targets.fats]] as const).map(([label, value]) => (
                <div key={label} className="flex flex-col">
                  <dt className="order-2 type-footnote text-muted-foreground">{label}</dt>
                  <dd className="type-title3 tabular-nums">{value} g</dd>
                </div>
              ))}
            </dl>
          </div>
        ) : (
          <PlanRow icon={Utensils} title="Nutrición" value={nutritionValue} detail={nutritionDetail} />
        )}
      </div>

      {!canApply ? (
        sellUpgrade ? (
          <div className="mt-4 space-y-1.5">
            <Button variant="tinted" size="lg" className="w-full" onClick={() => { void hapticTap(); onUpgrade(); }}>
              <LockKeyhole className="size-4" aria-hidden="true" />
              Aplicar con {plusName}
            </Button>
            <p className="text-center type-footnote text-muted-foreground">
              Bloqueado hasta tener {plusName}.
            </p>
          </div>
        ) : (
          <p className="mt-4 type-footnote font-semibold text-primary">Incluido en {plusName}.</p>
        )
      ) : (
        <div className="mt-4 space-y-2">
          <Button size="lg" className="w-full" onClick={onApply}>Aplicar todo</Button>
          <p className="text-center type-footnote text-muted-foreground">
            Cambia tu rutina, tus macros y tus comidas. Si tienes rutina propia, se guarda en Mis rutinas.
          </p>
        </div>
      )}
    </section>
  );
}
