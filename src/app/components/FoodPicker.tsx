import { useState } from "react";
import { X } from "lucide-react";
import { ChipGroup } from "@/shared/components/ui/chip-group";
import { Input } from "@/shared/components/ui/input";
import { addToList, toggleInList } from "@/shared/lib/foodPrefs";
import { hapticSelection } from "@/shared/lib/native";

/**
 * Lista de comidas en chips (`FoodPicker` en la app): las sugerencias se marcan y lo que se escribe pasa a
 * ser un chip con Intro, con una coma o al salir del campo. Tocar un chip propio lo quita.
 */
export function FoodPicker({ header, note, options = [], value, onChange, placeholder }: {
  header?: string;
  note?: string;
  options?: readonly string[];
  value: string[];
  onChange: (next: string[]) => void;
  placeholder: string;
}) {
  const [draft, setDraft] = useState("");
  const own = value.filter((v) => !options.includes(v));
  const commit = (text: string) => {
    setDraft("");
    const next = addToList(value, text, options);
    if (next.length !== value.length) { void hapticSelection(); onChange(next); }
  };
  return (
    <section className="space-y-3">
      {header && <p className="type-group-header px-4">{header}</p>}
      {options.length > 0 && <ChipGroup options={options} isOn={(v) => value.includes(v)} onToggle={(v) => onChange(toggleInList(value, v))} />}
      {own.length > 0 && (
        <div className="flex flex-wrap gap-2">
          {own.map((v) => (
            <button key={v} type="button" aria-label={`Quitar ${v}`}
              onClick={() => { void hapticSelection(); onChange(value.filter((x) => x !== v)); }}
              className="flex h-9 max-w-full items-center gap-1.5 rounded-full bg-foreground pl-3.5 pr-2.5 type-subhead font-semibold text-background transition-opacity active:opacity-60">
              <span className="truncate">{v}</span>
              <X className="h-3.5 w-3.5 shrink-0" strokeWidth={2.75} aria-hidden="true" />
            </button>
          ))}
        </div>
      )}
      <Input autoComplete="off" enterKeyHint="done" aria-label={placeholder} placeholder={placeholder} value={draft}
        onChange={(e) => (/[,;]/.test(e.target.value) ? commit(e.target.value) : setDraft(e.target.value))}
        onKeyDown={(e) => { if (e.key === "Enter" && !e.nativeEvent.isComposing) { e.preventDefault(); commit(draft); } }}
        onBlur={() => { if (draft.trim()) commit(draft); }} />
      {note && <p className="px-4 type-footnote text-muted-foreground">{note}</p>}
    </section>
  );
}
