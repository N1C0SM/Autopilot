import type { ComponentType } from "react";
import { Users, PersonStanding, TrendingUp } from "lucide-react";
import { NutritionIcon } from "@/app/components/mobile/tabIcons";
import { plusPerks, type PlusFacts, type PlusPerk } from "@/shared/lib/plusPerks";
import { cn } from "@/shared/lib/utils";

const ICONS: Record<PlusPerk["id"], ComponentType<{ className?: string; strokeWidth?: number | string }>> = { meals: NutritionIcon, scan: PersonStanding, load: TrendingUp, rank: Users };

/** Lo que Plus incluye de verdad (`PlusPerkList` en la app); con `facts`, contado con lo tuyo. `plain`: dentro de otra tarjeta. */
export default function PlusPerkList({ delay = 0, facts, plain = false }: { delay?: number; facts?: PlusFacts; plain?: boolean }) {
  return (
    <ul className={cn("w-full text-left", !plain && "surface-card px-4 py-1.5")}>
      {plusPerks(facts).map(({ id, title, detail }, i) => {
        const Icon = ICONS[id];
        return (
          <li key={id} className={cn("flex items-center gap-3 py-2.5", !plain && "reveal-up")} style={plain ? undefined : { animationDelay: `${delay + i * 170}ms` }}>
            <span aria-hidden className="flex w-8 shrink-0 items-center justify-center"><Icon className="h-6 w-6" strokeWidth={1.6} /></span>
            <span className="min-w-0">
              <span className="block type-headline">{title}</span>
              <span className="block type-subhead text-muted-foreground">{detail}</span>
            </span>
          </li>
        );
      })}
    </ul>
  );
}
