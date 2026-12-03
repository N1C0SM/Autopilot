import { hapticSelection } from "@/shared/lib/native";
import { cn } from "@/shared/lib/utils";

/** Chips de selección múltiple (tipo checkbox), en píldora: dorado suave si está marcado. */
export function ChipGroup({ header, options, isOn, onToggle }: {
  header?: string;
  options: readonly string[];
  isOn: (v: string) => boolean;
  onToggle: (v: string) => void;
}) {
  return (
    <section>
      {/* Misma cabecera que los grupos de lista (ListGroup): alineada con sus filas, sin negrita. */}
      {header && <p className="type-group-header px-4 pb-1.5">{header}</p>}
      <div className="flex flex-wrap gap-2">
        {options.map((o) => {
          const on = isOn(o);
          return (
            <button
              key={o}
              type="button"
              role="checkbox"
              aria-checked={on}
              onClick={() => { void hapticSelection(); onToggle(o); }}
              className={cn(
                // Texto con la raya dorada (rediseño 12-2026), sin cápsulas.
                "relative flex h-10 items-center gap-1.5 pr-3 type-subhead transition-colors after:absolute after:bottom-1.5 after:left-0 after:right-3 after:h-[2px] active:opacity-60",
                on ? "font-semibold text-foreground after:bg-primary" : "font-medium text-muted-foreground after:bg-transparent",
              )}
            >
              {o}
            </button>
          );
        })}
      </div>
    </section>
  );
}
