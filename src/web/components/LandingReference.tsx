import type { Ref } from "react";
import { Check } from "lucide-react";
import { perDayAnchor, usePlanAvailability } from "@/shared/lib/planCatalog";
import type { PlanKey } from "@/shared/config/tiers";
import { pillGold, pillLine } from "@/web/components/LandingSections";

const price = (n: number) => Number.isInteger(n) ? String(n) : n.toFixed(2).replace(".", ",");

// ─── PLANES ───────────────────────────────────────────────────────────────────

export function RefPlans({ onSelect, innerRef }: { onSelect: (plan: PlanKey) => void; innerRef: Ref<HTMLElement> }) {
  const a = usePlanAvailability();
  const free = a.plans.find((p) => p.key === "free");
  const plus = a.plus ? a.plans.find((p) => p.key === "training") : undefined;

  return (
    <section id="precios" ref={innerRef} aria-labelledby="precios-t" className="scroll-mt-20 px-6 py-20 sm:py-28 lg:px-10">
      <div className="mx-auto max-w-[1160px]">

        <div className="mb-10 sm:mb-14">
          <h2 id="precios-t" className="text-[clamp(38px,5vw,64px)] font-semibold leading-[1.04] tracking-[-0.035em]">
            Free para registrar.
            <br />
            Plus para progresar.
          </h2>
        </div>

        <div className="grid gap-4 md:grid-cols-2">

          {free && (
            <div className="flex flex-1 flex-col rounded-sheet bg-card p-7 sm:p-8">
              <p className="type-title3">{free.name}</p>
              <div className="mt-4 flex items-baseline gap-2">
                <span className="type-figure text-[58px] text-foreground">0</span>
                <span className="type-title3 text-muted-foreground">€</span>
              </div>
              <p className="mt-1 type-footnote text-muted-foreground">Para siempre</p>
              <ul className="mt-8 flex-1 space-y-3 sep-t pt-6">
                {free.features.slice(0, 5).map((f) => (
                  <li key={f} className="flex gap-3 type-subhead text-muted-foreground">
                    <Check className="mt-0.5 h-4 w-4 shrink-0 text-muted-foreground" />{f}
                  </li>
                ))}
              </ul>
              <button type="button" onClick={() => onSelect("free")} className={`${pillLine} mt-8 h-12 w-full type-headline`}>
                Crear cuenta
              </button>
            </div>
          )}

          {plus && (
            <div className="flex flex-1 flex-col rounded-sheet bg-card p-7 sm:p-8">
              <p className="type-title3">{plus.name}</p>
              <div className="mt-4 flex items-baseline gap-2">
                <span className="type-figure text-[58px] text-foreground">{price(plus.price)}</span>
                <span className="type-title2 text-muted-foreground">€</span>
              </div>
              <p className="mt-1 type-footnote text-muted-foreground">
                al mes{plus.trial_days > 0 ? ` · ${plus.trial_days} días de prueba` : ""}
              </p>
              <p className="mt-0.5 type-footnote text-muted-foreground">
                {[perDayAnchor(plus.price), "sin permanencia"].filter(Boolean).join(" · ")}
              </p>
              <ul className="mt-8 flex-1 space-y-3 sep-t pt-6">
                {plus.features.slice(0, 5).map((f) => (
                  <li key={f} className="flex gap-3 type-subhead text-foreground">
                    <Check className="mt-0.5 h-4 w-4 shrink-0 text-muted-foreground" />{f}
                  </li>
                ))}
              </ul>
              <button type="button" onClick={() => onSelect("training")} className={`${pillGold} mt-8 h-12 w-full type-headline`}>
                Probar {plus.name}
              </button>
            </div>
          )}
        </div>

      </div>
    </section>
  );
}
