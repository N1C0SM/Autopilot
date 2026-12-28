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
              // Fichas como en la app (`choiceFill`): la elegida, en blanco sobre negro.
              className={cn("flex h-9 items-center rounded-full px-3.5 type-subhead transition-colors active:opacity-60",
                on ? "bg-foreground font-semibold text-background" : "bg-card text-foreground")}
            >
              {o}
            </button>
          );
        })}
      </div>
    </section>
  );
}
