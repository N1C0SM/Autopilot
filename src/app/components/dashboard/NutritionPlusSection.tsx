import { hapticTap } from "@/shared/lib/native";
import { isIOSNative } from "@/shared/lib/platform";
import { usePlanAvailability } from "@/shared/lib/planCatalog";
import { Button } from "@/shared/components/ui/button";
import { PlusBadge } from "@/shared/components/ui/plus-badge";

/** Lo que Plus añade a Nutrición (el mismo texto en la app). */
export const NUTRITION_PLUS_ROW = { title: "Comidas de cada día", detail: "Ajustadas a tus macros y a lo que te gusta." } as const;

/** Platos de ejemplo (marcados como tal, nunca como suyos): `plusPreview` en la app. */
export const NUTRITION_PLUS_PREVIEW = [
  ["Desayuno", "Avena con yogur griego, arándanos y almendras", "580"],
  ["Comida", "Pollo a la plancha con arroz integral y verduras", "720"],
  ["Cena", "Salmón al horno con patata y ensalada", "640"],
] as const;

/**
 * Nutrición en Gratis (rediseño 12-2026, igual que `plusRow` en la app): el titular con su insignia
 * y tres filas de ejemplo que se funden hacia abajo. Si Plus está oculto en Admin → Planes no se
 * muestra; en iOS no enlaza a pagos externos (normas de la App Store).
 */
export default function NutritionPlusSection({ onUpgrade }: { onUpgrade?: () => void }) {
  const { plus } = usePlanAvailability();
  if (!plus) return null;
  const canUpgrade = Boolean(onUpgrade) && !isIOSNative();
  return (
    <section aria-label={`${NUTRITION_PLUS_ROW.title}, incluido en Plus. ${NUTRITION_PLUS_ROW.detail}`} className="surface-card p-4">
      <div className="flex items-start gap-3">
        <div className="min-w-0 flex-1">
          <h3 className="type-title3">{NUTRITION_PLUS_ROW.title}</h3>
          <p className="mt-1 type-subhead text-muted-foreground">{NUTRITION_PLUS_ROW.detail}</p>
        </div>
        <PlusBadge />
      </div>
      <p aria-hidden="true" className="mt-4 type-footnote text-muted-foreground">Ejemplo de un día</p>
      <ul aria-hidden="true" className="pointer-events-none mt-1 [mask-image:linear-gradient(to_bottom,black,rgba(0,0,0,0.6),transparent)]">
        {NUTRITION_PLUS_PREVIEW.map(([moment, dish, kcal]) => (
          <li key={moment} className="flex items-start gap-3.5 py-3">
            <span className="min-w-0 flex-1">
              <span className="block type-headline">{moment}</span>
              <span className="block truncate type-subhead text-muted-foreground">{dish}</span>
            </span>
            <span className="text-right">
              <span className="block type-figure text-[21px] tabular-nums">{kcal}</span>
              <span className="block type-footnote text-muted-foreground">kcal</span>
            </span>
          </li>
        ))}
      </ul>
      {canUpgrade && (
        <Button size="lg" className="mt-2 w-full" onClick={() => { void hapticTap(); onUpgrade?.(); }}>
          Ver Autopilot Plus
        </Button>
      )}
    </section>
  );
}
