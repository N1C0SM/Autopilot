import type { ReactNode } from "react";
import { Check, Dumbbell } from "lucide-react";
import { figureSlug } from "@/shared/lib/bundledFigure";
import { hueClass, hueTop, sessionHue } from "@/shared/lib/sessionHue";
import { cn } from "@/shared/lib/utils";

/** La figura quieta de la sesión: la del primer ejercicio que la tiene. */
export const sessionFigure = (names: string[]): string | null => {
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
  // Los colores de sus sesiones, de la primera a la última.
  const hues = figures.map((name) => sessionHue([name]));
  const background = hues.length > 1 ? `linear-gradient(90deg, ${hues.map((hue) => hueTop(hue)).join(", ")})` : undefined;
  return (
    <span aria-hidden="true" style={{ background }} className={cn(hueClass(hues[0] ?? "core"), "cover-light flex items-center justify-center overflow-hidden", className)}>
      {figures.length ? figures.map((name) => (
        <img key={name} src={sessionFigure([name]) ?? undefined} alt="" loading="lazy" decoding="async" className="cover-figure -mx-2 h-full min-w-0 flex-1 object-contain" />
      )) : <Dumbbell className="h-10 w-10 opacity-20" strokeWidth={1} />}
    </span>
  );
};

interface Props {
  name: string;
  line?: string;
  /** Ejercicios de la sesión: de ahí sale la figura. */
  exercises: string[];
  /** `hero`: la portada de Hoy. `row`: la de cada sesión en Entreno. */
  size?: "hero" | "row";
  done?: boolean;
  /** La figura se mueve: solo en la portada que se está viendo. */
  live?: boolean;
  /** El botón (o los botones). */
  children?: ReactNode;
  heading?: "h3" | "p";
}

/** Portada de una sesión: su color, la figura de su ejercicio (en Hoy, haciéndolo), el nombre, una línea y un botón. La misma en Hoy y Entreno (`SessionCover` en la app). */
export function SessionCover({ name, line, exercises, size = "hero", done = false, live = false, children, heading: Heading = "h3" }: Props) {
  const figure = sessionFigure(exercises), hero = size === "hero";
  const image = figure
    ? (
      <picture className="contents">
        {live && <source media="(prefers-reduced-motion: no-preference)" srcSet={figure.replace("/poster/", "/")} />}
        <img src={figure} alt="" decoding="async" draggable={false} className="cover-figure h-full w-full object-contain" />
      </picture>
    )
    : <Dumbbell aria-hidden="true" strokeWidth={0.75} className="h-full w-full p-14 opacity-15" />;
  const tone = hueClass(sessionHue(exercises));
  const text = (
    <>
      <div className="flex items-center gap-2">
        <Heading className={cn("min-w-0 break-words", hero ? "!text-[34px] !font-extrabold !leading-[38px] tracking-tight" : "type-title2")}>{name}</Heading>
        {done && <CoverCheck />}
      </div>
      {line && <p className={cn("mt-0.5 tabular-nums opacity-80", hero ? "type-body" : "type-subhead")}>{line}</p>}
    </>
  );
  return hero ? (
    <div data-cover className={cn(tone, "cover-light overflow-hidden rounded-[26px] p-[18px]")}>
      <div aria-hidden="true" className="mx-auto h-[clamp(190px,28svh,260px)] w-full max-w-[340px]">{image}</div>
      <div className="mt-4">{text}</div>
      {children && <div className="mt-4">{children}</div>}
    </div>
  ) : (
    <div data-cover className={cn(tone, "cover-light cover-light-row overflow-hidden rounded-[22px] p-4")}>
      <div aria-hidden="true" className={cn("pointer-events-none absolute right-2 top-1/2 h-[138px] w-[138px] -translate-y-1/2")}>{image}</div>
      <div className="relative flex min-h-[112px] flex-col justify-center pr-[42%]">
        {text}
        {!done && children && <div className="mt-3">{children}</div>}
      </div>
    </div>
  );
}

const CoverCheck = () => (
  <span role="img" aria-label="Hecho" className="flex h-6 w-6 shrink-0 items-center justify-center rounded-[8px] bg-foreground text-background">
    <Check className="h-3.5 w-3.5" strokeWidth={3} aria-hidden="true" />
  </span>
);

/** La figura de un ejercicio sobre su color: la miniatura de sesiones y del entreno a medias (`HueTile` en la app). */
export const HueTile = ({ exercises, size = 56, className }: { exercises: string[]; size?: number; className?: string }) => {
  const figure = sessionFigure(exercises);
  return (
    <span aria-hidden="true" className={cn("flex shrink-0 items-center justify-center overflow-hidden", hueClass(sessionHue(exercises)), className)}
      style={{ width: size, height: size, borderRadius: size * 0.27, padding: size * 0.06 }}>
      {figure ? <img src={figure} alt="" loading="lazy" decoding="async" className="cover-figure h-full w-full object-contain" /> : <Dumbbell className="h-1/2 w-1/2" strokeWidth={1.75} />}
    </span>
  );
};
