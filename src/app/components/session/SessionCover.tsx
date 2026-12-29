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
  /** El botón (o los botones). */
  children?: ReactNode;
  heading?: "h3" | "p";
}

/**
 * Portada de una sesión: su nombre, una línea, la figura de su ejercicio y un botón. La misma en Hoy, Entreno y el entreno
 * activo (`SessionCover` en la app). Sin fotos de archivo: la imagen es siempre el
 * ejercicio. Siempre del mismo color, la superficie de la app; el amarillo queda para el botón y lo hecho.
 */
export function SessionCover({ name, line, exercises, size = "hero", done = false, children, heading: Heading = "h3" }: Props) {
  const figure = sessionFigure(exercises), hero = size === "hero";
  const image = figure
    ? <img src={figure} alt="" decoding="async" draggable={false} className="h-full w-full object-contain dark:brightness-[1.35]" />
    : <Dumbbell aria-hidden="true" strokeWidth={1.25} className={cn("h-full w-full opacity-15", hero ? "p-10" : "p-6")} />;
  return (
    <div data-cover className={cn("surface-card relative overflow-hidden rounded-sheet", hero ? "p-5" : "p-4")}>
      <div className={cn(!hero && "flex min-h-[116px] items-stretch gap-2")}>
        <div className={cn("relative min-w-0", !hero && "flex flex-1 flex-col")}>
          <div className="flex items-start gap-3">
            <div className="min-w-0 flex-1">
              <Heading className={cn("break-words", hero ? "type-title1" : "type-title3")}>{name}</Heading>
              {line && <p className="mt-0.5 type-subhead tabular-nums text-muted-foreground">{line}</p>}
            </div>
            {done && hero && <CoverCheck />}
          </div>
          {!hero && <div className="mt-auto pt-3">{done ? <CoverCheck /> : children}</div>}
        </div>
        {hero ? <div className="mx-auto mt-1 h-[190px] w-full max-w-[280px]">{image}</div>
          : <div className={cn("-my-1 w-[124px] shrink-0", done && "opacity-60")}>{image}</div>}
      </div>
      {hero && children && <div className="mt-3">{children}</div>}
    </div>
  );
}

const CoverCheck = () => (
  <span role="img" aria-label="Hecho" className="flex h-7 w-7 shrink-0 items-center justify-center rounded-full bg-primary">
    <Check className="h-4 w-4 text-primary-foreground" strokeWidth={3} aria-hidden="true" />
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
