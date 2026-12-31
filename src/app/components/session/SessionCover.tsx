import type { ReactNode } from "react";
import { Check, ChevronRight, Dumbbell } from "lucide-react";
import { figureSlug } from "@/shared/lib/bundledFigure";
import { replacementFigure } from "@/shared/lib/exerciseLightMedia";
import { cn } from "@/shared/lib/utils";

/** La figura quieta de la sesión: la del primer ejercicio que la tiene. */
export const sessionFigure = (names: string[]): string | null => {
  const changed = names.map(replacementFigure).find(Boolean);
  if (changed) return changed;
  const slug = names.map((name) => figureSlug(name)).find(Boolean);
  return slug ? `/figuras/poster/${slug}.webp` : null;
};

/** El ejercicio que representa a cada sesión: el primero con figura que no lleve ya otra de la misma rutina (`coverFigures` en la app). */
export const coverFigures = (sessions: { day: string; exercises?: { name: string }[] }[]): Record<string, string> => {
  const used = new Set<string>(), result: Record<string, string> = {};
  for (const session of sessions) {
    const drawn = (session.exercises ?? []).map((exercise) => exercise.name).filter((name) => figureSlug(name));
    const pick = drawn.find((name) => !used.has(figureSlug(name) as string)) ?? drawn[0];
    if (pick) { used.add(figureSlug(pick) as string); result[session.day] = pick; }
  }
  return result;
};

/** La portada de una rutina: las figuras de sus tres primeras sesiones juntas, para reconocerla de un vistazo. */
export const RoutineCover = ({ days, className }: { days: { day: string; exercises?: { name: string }[] }[]; className?: string }) => {
  const figures = [...new Set(Object.values(coverFigures(days.map((day, i) => ({ ...day, day: String(i) })))))].slice(0, 3);
  return (
    <span aria-hidden="true" className={cn("tone-beige cover-light flex items-center justify-center overflow-hidden", className)}>
      {figures.length ? figures.map((name) => (
        <img key={name} src={sessionFigure([name]) ?? undefined} alt="" loading="lazy" decoding="async" className="cover-figure -mx-2 h-full min-w-0 flex-1 object-contain" />
      )) : <Dumbbell className="h-10 w-10 opacity-20" strokeWidth={1} />}
    </span>
  );
};

/** La portada de una rutina: su foto o, sin ella, las figuras de sus sesiones. */
export const RoutinePhoto = ({ url, days, className }: { url?: string | null; days: { day: string; exercises?: { name: string }[] }[]; className?: string }) =>
  url ? <img src={url} alt="" loading="lazy" decoding="async" className={cn("w-full bg-secondary object-cover", className)} /> : <RoutineCover days={days} className={cn("w-full px-5 py-3", className)} />;

interface Props {
  name: string;
  line?: string;
  /** El día, cuando no es hoy. */
  day?: string;
  /** Ejercicios de la sesión: de ahí sale la figura. */
  exercises: string[];
  done?: boolean;
  /** El botón (o los botones). */
  children?: ReactNode;
}

/** Portada de Hoy: el nombre y una línea a la izquierda, la figura de su ejercicio a la derecha y el botón debajo (`SessionCover` en la app). */
export function SessionCover({ day, name, line, exercises, done = false, children }: Props) {
  const figure = sessionFigure(exercises);
  return (
    <div data-cover className="tone-beige cover-light overflow-hidden rounded-[20px] p-4">
      <div className={cn("grid", children ? "min-h-[184px]" : "min-h-[246px]", "grid-cols-[minmax(0,1fr)_minmax(0,1.15fr)] gap-2")}>
        <div className="self-end pb-1">
          {day && <p className="type-subhead font-semibold opacity-60">{day}</p>}
          <h3 className="break-words !text-[30px] !font-bold !leading-[34px] tracking-tight">{name}</h3>
          {line && <p className="mt-1 type-subhead tabular-nums opacity-80">{line}</p>}
          {done && <div className="mt-3"><CoverCheck /></div>}
        </div>
        <div aria-hidden="true" className="relative">
          {figure
            ? (
              <img src={figure} alt="" decoding="async" draggable={false} className="cover-figure absolute inset-0 h-full w-full object-contain" />
            )
            : <Dumbbell strokeWidth={0.75} className="absolute inset-0 h-full w-full p-10 opacity-15" />}
        </div>
      </div>
      {children && <div className="mt-3">{children}</div>}
    </div>
  );
}

/** Una sesión en la lista de su rutina: al tocarla se ven sus ejercicios; solo la que toca lleva botón (`SessionLine` en la app). */
export const SessionLine = ({ name, line, exercises, done = false, onOpen, children }: Props & { onOpen: () => void }) => (
  <li data-cover className="flex items-center gap-3 pr-4 [&+li]:sep-t">
    <button type="button" onClick={onOpen} aria-label={`${name}${line ? `, ${line}` : ""}${done ? ", hecha" : ""}. Ver ejercicios`}
      className="flex min-w-0 flex-1 items-center gap-3 py-3 pl-3 text-left transition-opacity active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-ring">
      <HueTile exercises={exercises} size={60} />
      <span className="min-w-0 flex-1">
        <span className="block truncate type-headline">{name}</span>
        {line && <span className="mt-0.5 line-clamp-2 block type-footnote tabular-nums text-muted-foreground">{line}</span>}
      </span>
    </button>
    {children ?? (done ? <CoverCheck /> : <ChevronRight className="h-4 w-4 shrink-0 text-muted-foreground/70" strokeWidth={2.5} aria-hidden="true" />)}
  </li>
);

const CoverCheck = () => (
  <span role="img" aria-label="Hecho" className="flex h-6 w-6 shrink-0 items-center justify-center rounded-[8px] bg-[hsl(73_35%_38%)] text-white">
    <Check className="h-3.5 w-3.5" strokeWidth={3} aria-hidden="true" />
  </span>
);

/** La figura de un ejercicio sobre beige: la miniatura de sesiones y del entreno a medias (`HueTile` en la app). */
export const HueTile = ({ exercises, size = 56, className }: { exercises: string[]; size?: number; className?: string }) => {
  const figure = sessionFigure(exercises);
  return (
    <span aria-hidden="true" className={cn("flex shrink-0 items-center justify-center overflow-hidden", "tone-beige", className)}
      style={{ width: size, height: size, borderRadius: size * 0.2, padding: size * 0.06 }}>
      {figure ? <img src={figure} alt="" decoding="async" className="cover-figure h-full w-full object-contain" /> : <Dumbbell className="h-1/2 w-1/2" strokeWidth={1.75} />}
    </span>
  );
};
