import type { ReactNode } from "react";
import { Check, Dumbbell } from "lucide-react";
import { figureSlug } from "@/shared/lib/bundledFigure";
import { cn } from "@/shared/lib/utils";

/** La figura quieta de la sesión: la del primer ejercicio que la tiene. */
export const sessionFigure = (names: string[]): string | null => {
  const slug = names.map((name) => figureSlug(name)).find(Boolean);
  return slug ? `/figuras/poster/${slug}.webp` : null;
};

interface Props {
  name: string;
  line?: string;
  /** Ejercicios de la sesión: de ahí sale la figura. */
  exercises: string[];
  /** `hero`: la portada de Hoy. `row`: la de cada sesión en Entreno. */
  size?: "hero" | "row";
  done?: boolean;
  /** Lo que toca, en filas (nombre, series y kilos): la portada de Hoy es un registro, no un cartel. */
  rows?: { name: string; sets: string; load?: string }[];
  /** Un dato bajo la línea: «Última vez» y sus kilos. */
  note?: { label: string; value: string };
  /** El botón (o los botones). */
  children?: ReactNode;
  heading?: "h3" | "p";
}

/**
 * Portada de una sesión: su nombre, una línea, la figura de su ejercicio, lo que toca en filas y un botón. La misma en Hoy, Entreno y el entreno
 * activo (`SessionCover` en la app). Sin fotos de archivo: la imagen es siempre el
 * ejercicio. Siempre del mismo color, la superficie de la app; el amarillo queda para el botón y lo hecho.
 */
export function SessionCover({ name, line, exercises, size = "hero", done = false, rows = [], note, children, heading: Heading = "h3" }: Props) {
  const figure = sessionFigure(exercises), hero = size === "hero";
  return (
    <div data-cover className={cn("surface-card relative overflow-hidden", hero ? "p-[18px]" : "p-4")}>
      <div className="flex items-center gap-3">
        <div className="min-w-0 flex-1">
          <div className="flex items-center gap-2">
            <Heading className={cn("min-w-0 break-words", hero ? "type-title1" : "type-title3")}>{name}</Heading>
            {done && <CoverCheck />}
          </div>
          {line && <p className="mt-0.5 type-subhead tabular-nums text-muted-foreground">{line}</p>}
          {note && <p className="mt-2.5 type-subhead text-muted-foreground">{note.label}<span className="block type-headline tabular-nums text-foreground">{note.value}</span></p>}
          {!hero && !done && children && <div className="mt-3">{children}</div>}
        </div>
        <div className={cn("shrink-0", hero ? "h-[128px] w-[128px]" : "h-[92px] w-[92px]", done && !hero && "opacity-60")}>
          {figure
            ? <img src={figure} alt="" decoding="async" draggable={false} className="h-full w-full object-contain dark:brightness-[1.35]" />
            : <Dumbbell aria-hidden="true" strokeWidth={1.25} className="h-full w-full p-7 opacity-15" />}
        </div>
      </div>
      {rows.length > 0 && (
        <ul className="mt-3">
          {rows.map((row, i) => (
            <li key={`${row.name}-${i}`} className="flex min-h-[42px] items-center gap-3 sep-t type-callout">
              <span className="min-w-0 flex-1 truncate">{row.name}</span>
              <span className="shrink-0 tabular-nums text-muted-foreground">{row.sets}</span>
              {row.load && <span className="min-w-[58px] shrink-0 text-right font-semibold tabular-nums">{row.load}</span>}
            </li>
          ))}
        </ul>
      )}
      {hero && children && <div className="mt-3">{children}</div>}
    </div>
  );
}

const CoverCheck = () => (
  <span role="img" aria-label="Hecho" className="flex h-6 w-6 shrink-0 items-center justify-center rounded-[8px] bg-primary">
    <Check className="h-3.5 w-3.5 text-black" strokeWidth={3} aria-hidden="true" />
  </span>
);

/** Fila de «lo que viene»: figura, antetítulo, nombre y un dato a la derecha (`FigureRow` en la app). */
export const FigureRow = ({ caption, title, trailing, exercises }: { caption: string; title: string; trailing?: string; exercises: string[] }) => {
  const figure = sessionFigure(exercises);
  return (
    <span className="surface-card flex items-center gap-3 p-3">
      <span className="flex h-14 w-14 shrink-0 items-center justify-center rounded-[16px] bg-secondary p-1">
        {figure ? <img src={figure} alt="" decoding="async" className="h-full w-full object-contain" /> : <Dumbbell className="h-6 w-6 text-muted-foreground" strokeWidth={1.5} aria-hidden="true" />}
      </span>
      <span className="min-w-0 flex-1">
        <span className="block type-footnote text-muted-foreground">{caption}</span>
        <span className="block truncate type-headline">{title}</span>
      </span>
      {trailing && <span className="shrink-0 pr-1 type-subhead tabular-nums text-muted-foreground">{trailing}</span>}
    </span>
  );
};
