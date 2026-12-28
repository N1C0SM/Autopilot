import type { ReactNode } from "react";
import { Check, CheckCircle2 } from "lucide-react";
import { Spinner } from "@/shared/components/ui/spinner";

/**
 * Portada de Nutrición (`MealCover` en la app), con el dibujo exacto de la sesión de Hoy: foto a sangre
 * fundida a negro, oscura en los dos modos, antetítulo, nombre grande, una o dos líneas y el botón dorado.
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
      <span className="flex items-center gap-2 type-kicker text-white/80">
        {done && <CheckCircle2 aria-hidden="true" className="h-4 w-4" strokeWidth={2.5} />}
        {kicker}
      </span>
      <span className="mt-2 line-clamp-2 break-words pb-1 type-figure text-[28px] leading-[1.05] text-white sm:text-[30px]">{title}</span>
      {lines.map((line, i) => <span key={i} className={`${i === 0 ? "mt-1.5" : "mt-0.5"} line-clamp-2 type-subhead tabular-nums text-white/75`}>{line}</span>)}
      {loading && <span className="mt-4"><Spinner size="lg" label={title} className="text-white" /></span>}
    </>
  );
  const box = `relative flex min-h-[270px] w-full flex-col justify-end px-5 pt-6 text-left ${action ? "pb-[88px]" : "pb-6"} sm:min-h-[320px] lg:min-h-[440px] sm:px-7`;
  return (
    <section aria-label={kicker} className="dark relative overflow-hidden rounded-sheet bg-black text-white">
      {photo && (
        <span aria-hidden="true" className="absolute inset-0">
          <img key={photo} src={photo} alt="" decoding="async" className="h-full w-full object-cover" />
          <span className="absolute inset-0 bg-[linear-gradient(to_top,rgb(0_0_0/0.92)_0%,rgb(0_0_0/0.6)_40%,transparent_75%)]" />
        </span>
      )}
      {onOpen
        ? <button type="button" onClick={onOpen} className={`${box} focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring`}>{body}</button>
        : <div className={box}>{body}</div>}
      {action && (
        <button type="button" onClick={action.run}
          className="btn-gold absolute inset-x-5 bottom-5 flex h-12 items-center justify-center gap-2 rounded-full bg-primary type-headline text-primary-foreground transition-transform duration-150 active:scale-[0.98] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring sm:inset-x-7">
          {action.check && <Check aria-hidden="true" className="h-4 w-4" strokeWidth={3} />}
          {action.label}
        </button>
      )}
    </section>
  );
}
