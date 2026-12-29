import type { ReactNode } from "react";
import { Check, CheckCircle2 } from "lucide-react";
import { Spinner } from "@/shared/components/ui/spinner";

/**
 * Portada de Nutrición (`MealCover` en la app), como la portada de la sesión de Hoy: la
 * superficie de la app, el nombre, una o dos líneas, el plato en redondo y el botón.
 */
export default function MealCover({ kicker, done = false, title, lines, photo, loading = false, onOpen, action }: {
  kicker: string;
  done?: boolean;
  title: string;
  lines: ReactNode[];
  photo?: string | null;
  loading?: boolean;
  onOpen?: () => void;
  action?: { label: string; check?: boolean; run: () => void };
}) {
  const body = (
    <>
      <span className="flex items-center gap-2 type-footnote text-muted-foreground">
        {done && <CheckCircle2 aria-hidden="true" className="h-4 w-4" strokeWidth={2} />}
        {kicker}
      </span>
      <span className="mt-0.5 line-clamp-2 break-words type-title1">{title}</span>
      {lines.map((line, i) => <span key={i} className="mt-0.5 line-clamp-2 type-subhead tabular-nums text-muted-foreground">{line}</span>)}
      {photo && <img key={photo} src={photo} alt="" decoding="async" className="mx-auto mt-4 h-[172px] w-[172px] rounded-full object-cover" />}
      {loading && <span className="mt-4 self-center"><Spinner size="lg" label={title} /></span>}
    </>
  );
  const box = "flex w-full flex-col text-left";
  return (
    <section aria-label={kicker} className="surface-card rounded-sheet p-5">
      {onOpen
        ? <button type="button" onClick={onOpen} className={`${box} rounded-card focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring`}>{body}</button>
        : <div className={box}>{body}</div>}
      {action && (
        <button type="button" onClick={action.run}
          className="btn-gold mt-4 flex h-12 w-full items-center justify-center gap-2 rounded-full bg-primary type-headline text-primary-foreground transition-transform duration-150 active:scale-[0.98] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
          {action.check && <Check aria-hidden="true" className="h-4 w-4" strokeWidth={3} />}
          {action.label}
        </button>
      )}
    </section>
  );
}
