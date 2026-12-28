import type { ReactNode } from "react";
import { Check } from "lucide-react";

interface Props { title: string; status: string; price?: string; perks: readonly string[]; current: boolean; children?: ReactNode }

/** Un plan de «Mi plan» (`planCard` en la app): nombre, precio, qué incluye y, si es el tuyo, la marca «Tu plan». */
export default function PlanCard({ title, status, price, perks, current, children }: Props) {
  return (
    <section aria-label={title} className="surface-card space-y-4 p-5">
      <div className="flex items-start justify-between gap-3">
        <div className="min-w-0">
          <h3 className="type-title1">{title}</h3>
          <p className="mt-0.5 type-subhead text-muted-foreground">{status}</p>
        </div>
        {current
          ? <span className="shrink-0 rounded-full bg-foreground px-3 py-1.5 type-footnote font-semibold text-background">Tu plan</span>
          : price ? <span className="shrink-0 type-headline">{price}</span> : null}
      </div>
      <ul className="space-y-2.5">
        {perks.map((perk) => (
          <li key={perk} className="flex items-start gap-3 type-body">
            <Check aria-hidden className={`mt-1 h-4 w-4 shrink-0 ${current ? "text-primary" : "text-muted-foreground"}`} strokeWidth={3} />{perk}
          </li>
        ))}
      </ul>
      {children}
    </section>
  );
}
