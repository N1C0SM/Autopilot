import { AppIconMark } from "@/shared/components/ui/app-icon-mark";
import { useRef, useState, type ElementType, type ReactNode } from "react";
import { buildWorkoutReview, type ReviewExercise } from "@/shared/lib/workoutReview";
import { compareTag, durationParts, groupedInt, kgText, muscleLine } from "@/shared/lib/workoutSummaryFormat";
import { hapticSelection, hapticTap } from "@/shared/lib/native";
import { cn } from "@/shared/lib/utils";
import type { WorkoutWins } from "@/shared/lib/workoutWins";
import { CountUp } from "@/shared/components/ui/count-up";
import { WorkoutStoryShare } from "@/app/components/dashboard/WorkoutStoryShare";
import { motion, useReducedMotion } from "framer-motion";
import { ArrowUpRight } from "lucide-react";
import { parsePositiveWeight } from "@/shared/lib/weight";
import { isWorkoutSetWarmup } from "@/shared/lib/workoutSet";

interface Props {
  /** Hoja al terminar: barra con «Listo» y pie fijo con Compartir. En línea: sin barra. */
  sheet?: boolean;
  onDone?: () => void;
  /** Título y descripción accesibles (DialogTitle/DialogDescription en la hoja). */
  Title?: ElementType;
  Desc?: ElementType;
  dateLabel: string;
  sessionTitle: string;
  totalVolume: number;
  previousVolume: number;
  completedSets: number;
  /** Duración real de la sesión (sin pausas); sin dato si la pantalla se abre después. */
  durationMs?: number | null;
  completedExercises: number;
  plannedExercises: number;
  rpe: number | null;
  records: string[];
  wins?: WorkoutWins | null;
  muscles: string[];
  muscleSetCounts: Record<string, number>;
  intensityFor: (muscle: string) => string;
  current: ReviewExercise[];
  previous: ReviewExercise[];
  /** Acción secundaria bajo las páginas (p. ej. «Guardar como rutina» tras un entreno vacío). */
  extraAction?: ReactNode;
  /** Foto real de un ejercicio hecho, para la historia que se comparte. */
  sharePhoto?: string | null;
}

const bestWeight = (exercise: ReviewExercise | undefined) =>
  Math.max(0, ...(exercise?.sets ?? []).filter((s) => s.done && !isWorkoutSetWarmup(s)).map((s) => parsePositiveWeight(s.weight) ?? 0));

/**
 * Resumen final en páginas que se deslizan enteras (resumen, músculos y comparación con la
 * próxima sesión), con puntos de página y una única acción principal: Compartir.
 */
export function WorkoutSummary({
  sheet = false,
  onDone,
  Title = "h2",
  Desc = "p",
  dateLabel,
  sessionTitle,
  totalVolume,
  previousVolume,
  completedSets,
  durationMs = null,
  completedExercises,
  plannedExercises,
  rpe,
  records,
  wins,
  muscles,
  muscleSetCounts,
  intensityFor: _intensityFor,
  current,
  previous,
  extraAction,
  sharePhoto = null,
}: Props) {
  const reduced = useReducedMotion();
  const scrollerRef = useRef<HTMLDivElement>(null);
  const [activePage, setActivePage] = useState(0);
  const [titleName, ...titleRest] = sessionTitle.split(" · ");
  const titleDetail = titleRest.join(" · ");
  const review = buildWorkoutReview(current, previous, rpe);
  const nextStep = review[0]?.proposal || "Mantén tu plan como referencia para la próxima sesión.";
  const hasVolume = totalVolume > 0;
  // Solo se celebra lo que sube: con menos volumen que la última vez, la cifra de hoy habla sola.
  const gain = previousVolume > 0 && hasVolume ? totalVolume - previousVolume : 0;
  const enter = (delay: number) => reduced
    ? {}
    : { initial: { y: 12, opacity: 0 }, animate: { y: 0, opacity: 1 }, transition: { delay, duration: 0.3 } };


  const stats: { label: string; value: string; unit?: string }[] = [
    { label: "Series", value: groupedInt(completedSets) },
    { label: "Ejercicios", value: String(completedExercises), unit: `/${plannedExercises}` },
  ];
  if (durationMs !== null && durationMs > 0) {
    const d = durationParts(durationMs);
    stats.push({ label: "Duración", value: d.value, unit: d.unit });
  }
  if (rpe !== null) stats.push({ label: "Esfuerzo", value: String(rpe), unit: "/10" });


  const musclesText = muscleLine(muscles, muscleSetCounts);

  // Las tres páginas abren con la misma tarjeta (rediseño 12-2026): la foto del entreno a sangre,
  // degradado a negro, la marca arriba y una cifra protagonista. Cambia solo el encuadre y el contenido.
  const hero = (h: { position: string; kicker: ReactNode; title: ReactNode; detail?: string; label: string; value: ReactNode; unit: string; note?: string | null }) => (
    <motion.div
      {...(reduced ? {} : { initial: { scale: 0.97, opacity: 0 }, animate: { scale: 1, opacity: 1 }, transition: { type: "spring", stiffness: 320, damping: 30 } })}
      className="relative isolate flex min-h-[380px] flex-col items-center justify-end overflow-hidden rounded-[28px] bg-card px-5 pb-7 pt-6 text-center"
    >
      {sharePhoto && (
        <img src={sharePhoto} alt="" aria-hidden="true" loading="eager" decoding="async" style={{ objectPosition: h.position }}
          className="absolute inset-0 -z-10 h-full w-full object-cover [filter:brightness(1.05)_contrast(0.92)_saturate(1.05)]" />
      )}
      <span aria-hidden="true" className="absolute inset-0 -z-10 bg-[linear-gradient(to_top,rgb(0_0_0/0.94)_0%,rgb(0_0_0/0.7)_45%,rgb(0_0_0/0.15)_100%)]" />
      {/* Velo corto arriba: el logo se lee sobre cualquier foto. */}
      <span aria-hidden="true" className="absolute inset-x-0 top-0 -z-10 h-36 bg-[linear-gradient(to_bottom,rgb(0_0_0/0.5)_0%,transparent_100%)]" />
      <span aria-hidden="true" className="pointer-events-none absolute -bottom-24 left-1/2 -z-10 h-72 w-96 -translate-x-1/2 rounded-full bg-[radial-gradient(closest-side,hsl(var(--brand)/0.22),transparent)]" />
      <span aria-hidden="true" className="absolute left-1/2 top-5 flex -translate-x-1/2 items-center gap-2">
        <AppIconMark size={24} />
        <span className="type-subhead font-semibold tracking-[-0.02em] text-white">Autopilot</span>
      </span>
      <header>
        {h.kicker}
        {h.title}
        {h.detail && <p className="mt-0.5 truncate type-subhead text-white/70">{h.detail}</p>}
      </header>
      <p className="mt-6 type-footnote font-semibold text-white/70">{h.label}</p>
      <p className="mt-1 whitespace-nowrap font-figure text-[53px] font-bold leading-[0.9] tabular-nums text-white">
        {h.value}
        <span className="ml-2 font-figure text-[22px] text-white/70">{h.unit}</span>
      </p>
      {h.note && (
        <motion.p {...enter(0.2)} className="mt-2 type-subhead font-semibold tabular-nums text-primary">{h.note}</motion.p>
      )}
    </motion.div>
  );
  const muscleOrder = [...muscles].sort((a, b) => (muscleSetCounts[b] ?? 0) - (muscleSetCounts[a] ?? 0));
  const muscleSets = muscles.reduce((sum, m) => sum + (muscleSetCounts[m] ?? 0), 0);
  const improved = review.filter((item) => compareTag(item).highlight).length;

  const pages: { key: string; label: string; body: ReactNode }[] = [
    {
      key: "summary",
      label: "Resumen",
      body: (
        <>
          {/* Rediseño 12-2026: la misma tarjeta que la historia que se comparte (foto del entreno a sangre,
              degradado a negro, la marca arriba y la cifra protagonista centrada). */}
          {hero({
            position: "50% 30%",
            kicker: <Desc className="type-footnote font-semibold text-white/75">Completado · {dateLabel}</Desc>,
            title: <Title className="mt-1 line-clamp-2 text-[30px] font-semibold leading-[1.1] tracking-[-0.02em] text-white">{titleName}</Title>,
            detail: titleDetail,
            label: hasVolume ? "Volumen total" : "Series completadas",
            value: <CountUp value={hasVolume ? totalVolume : completedSets} format={groupedInt} />,
            unit: hasVolume ? "kg" : completedSets === 1 ? "serie" : "series",
            note: gain > 0 ? `+${groupedInt(gain)} kg más que la última vez` : null,
          })}

          {/* Récords de la sesión: cada uno con su mejor peso y lo que sube. */}
          {records.length > 0 && (
            <motion.section {...enter(0.3)} aria-label="Récords personales" className="mt-7">
              <h3 className="type-kicker text-primary">
                {records.length === 1 ? "Nuevo récord personal" : `${records.length} récords personales`}
              </h3>
              <ul className="mt-2">
                {records.map((exerciseName) => {
                  const now = bestWeight(current.find((e) => e.name === exerciseName));
                  const before = bestWeight(previous.find((e) => e.name === exerciseName));
                  const up = now > 0 && before > 0 ? now - before : 0;
                  return (
                    <li key={exerciseName} className="flex min-h-[52px] items-center gap-3 border-t border-border py-2">
                      <span className="min-w-0 flex-1 truncate type-body font-semibold">{exerciseName}</span>
                      <span className="shrink-0 text-right">
                        {now > 0 && <span className="block whitespace-nowrap font-figure text-[18px] font-bold tabular-nums text-primary">{kgText(now)} kg</span>}
                        {up > 0 && <span className="block whitespace-nowrap type-footnote tabular-nums text-muted-foreground">+{kgText(up)} kg</span>}
                      </span>
                    </li>
                  );
                })}
              </ul>
            </motion.section>
          )}

          <motion.dl {...enter(0.4)} className="surface-card mt-7 grid grid-cols-2 gap-x-3 gap-y-[18px] p-4">
            {stats.map((stat) => (
              <div key={stat.label} className="min-w-0">
                <dt className="truncate type-subhead text-muted-foreground">{stat.label}</dt>
                <dd className="mt-0.5 whitespace-nowrap type-figure text-[30px] leading-tight tabular-nums">
                  {stat.value}
                  {stat.unit && <span className="ml-0.5 type-subhead text-muted-foreground">{stat.unit}</span>}
                </dd>
              </div>
            ))}
          </motion.dl>
        </>
      ),
    },
    ...(muscles.length
      ? [{
          key: "muscles",
          label: "Músculos",
          body: (
            <>
              {hero({
                position: "30% 25%",
                kicker: <p className="type-footnote font-semibold text-white/75">Músculos trabajados</p>,
                title: <h3 className="mt-1 line-clamp-2 text-[30px] font-semibold leading-[1.1] tracking-[-0.02em] text-white">{musclesText || "Sesión"}</h3>,
                label: "Series efectivas",
                value: <CountUp value={muscleSets} format={groupedInt} />,
                unit: muscleSets === 1 ? "serie" : "series",
                note: muscleOrder[0] ? `Más trabajado: ${muscleOrder[0]}` : null,
              })}
              {/* Barras de series (sin siluetas): el más trabajado manda la escala. */}
              <ul className="mt-7">
                {muscleOrder.map((muscle) => {
                  const count = muscleSetCounts[muscle] ?? 0;
                  const top = Math.max(1, ...Object.values(muscleSetCounts));
                  return (
                    <li key={muscle} className="border-t border-border py-3">
                      <div className="flex items-baseline gap-2">
                        <span className="min-w-0 flex-1 truncate type-body font-semibold">{muscle}</span>
                        <span className={cn("font-figure text-[13px] font-bold tabular-nums", count >= 3 ? "text-primary" : "text-muted-foreground")}>{groupedInt(count)}</span>
                        <span className="type-footnote text-muted-foreground">{count === 1 ? "serie" : "series"}</span>
                      </div>
                      <div aria-hidden="true" className="mt-2 h-1 bg-secondary">
                        <div className={cn("h-full", count >= 3 ? "bg-primary" : "bg-primary/45")} style={{ width: `${Math.round((count / top) * 100)}%` }} />
                      </div>
                    </li>
                  );
                })}
              </ul>
            </>
          ),
        }]
      : []),
    {
      // Comparación y próximo paso en una sola página: cada ejercicio con su cifra; las mejoras, en dorado.
      key: "compare",
      label: "Comparar",
      body: (
        <>
          {hero({
            position: "70% 30%",
            kicker: <p className="type-footnote font-semibold text-white/75">Frente a la última vez</p>,
            title: <h3 className="mt-1 text-[30px] font-semibold leading-[1.1] tracking-[-0.02em] text-white">Comparativa</h3>,
            label: review.length ? "Ejercicios que mejoran" : "Ejercicios de referencia",
            value: <CountUp value={review.length ? improved : completedExercises} format={groupedInt} />,
            unit: review.length ? `/${review.length}` : completedExercises === 1 ? "ejercicio" : "ejercicios",
            note: gain > 0 ? `+${groupedInt(gain)} kg de volumen` : null,
          })}
          {review.length ? (
            <ul className="mt-7">
              {review.slice(0, 6).map((item) => {
                const tag = compareTag(item);
                return (
                  <li key={item.name} className="flex min-h-[52px] items-center gap-3 border-t border-border py-2.5">
                    <span className="min-w-0 flex-1 truncate type-body font-semibold">{item.name}</span>
                    {/* La mejora no depende solo del dorado: lleva su flecha (como en la app). */}
                    <span
                      className={cn(
                        "inline-flex shrink-0 items-center gap-1 whitespace-nowrap type-kicker tabular-nums",
                        tag.highlight ? "text-primary" : "text-muted-foreground",
                      )}
                    >
                      {tag.highlight && <ArrowUpRight aria-hidden="true" className="h-3 w-3" strokeWidth={2.5} />}
                      {tag.highlight && <span className="sr-only">Mejora: </span>}
                      {tag.text}
                    </span>
                  </li>
                );
              })}
            </ul>
          ) : (
            <p className="mt-4 type-subhead text-muted-foreground">Esta sesión será tu referencia para la próxima.</p>
          )}
          <div className="mt-7 flex items-stretch gap-3.5">
            <span aria-hidden="true" className="w-[2px] shrink-0 bg-primary" />
            <div className="min-w-0">
              <p className="type-kicker text-muted-foreground">Próxima sesión</p>
              <p className="mt-1 type-body">{nextStep}</p>
            </div>
          </div>
        </>
      ),
    },
  ];

  const handleScroll = () => {
    const el = scrollerRef.current;
    if (!el || el.clientWidth === 0) return;
    setActivePage(Math.min(pages.length - 1, Math.max(0, Math.round(el.scrollLeft / el.clientWidth))));
  };
  const goTo = (index: number) => {
    const el = scrollerRef.current;
    el?.scrollTo({ left: index * el.clientWidth, behavior: reduced ? "auto" : "smooth" });
    setActivePage(index);
  };

  const pager = (
    <div className="flex min-h-0 flex-col">
      {/* Cada página ocupa todo el ancho y se desliza entera; la hoja mide lo que la página más alta. */}
      <div
        ref={scrollerRef}
        onScroll={handleScroll}
        aria-label="Resumen de la sesión"
        className="flex min-h-0 snap-x snap-mandatory overflow-x-auto overscroll-x-contain [scrollbar-width:none] [&::-webkit-scrollbar]:hidden"
      >
        {pages.map((page, i) => (
          <article
            key={page.key}
            aria-label={page.label}
            aria-hidden={i !== activePage || undefined}
            className={cn("flex w-full min-w-full shrink-0 snap-start snap-always flex-col overflow-y-auto", sheet ? "px-4 pb-2" : "")}
          >
            {page.body}
          </article>
        ))}
      </div>
      <div className="flex shrink-0 justify-center gap-2 py-3" role="group" aria-label={`Página ${activePage + 1} de ${pages.length}`}>
        {pages.map((page, i) => (
          <button
            key={page.key}
            type="button"
            aria-label={`Ver ${page.label.toLowerCase()}`}
            aria-current={i === activePage || undefined}
            onClick={() => { void hapticSelection(); goTo(i); }}
            className={cn(
              "relative h-[2px] transition-[width,background-color] duration-200 before:absolute before:-inset-x-[6px] before:-inset-y-3 before:content-['']",
              i === activePage ? "w-5 bg-primary" : "w-2 bg-foreground/25",
            )}
          />
        ))}
      </div>
    </div>
  );

  const worked = current.map((exercise) => ({ name: exercise.name, sets: exercise.sets.filter((set) => set.done && !isWorkoutSetWarmup(set)), kg: bestWeight(exercise) })).filter((e) => e.sets.length);
  const recordKg = bestWeight(current.find((e) => e.name === records[0]));
  const share = (
    <WorkoutStoryShare
      variant={sheet ? undefined : pages[activePage]?.key === "muscles" ? "musculos" : "resumen"}
      title={sessionTitle}
      volumeKg={totalVolume}
      sets={completedSets}
      // Los que tienen alguna serie hecha: parar a medias no es «0 ejercicios».
      exercises={current.filter((exercise) => exercise.sets.some((set) => set.done)).length}
      muscles={muscles}
      muscleSetCounts={muscleSetCounts}
      durationMs={durationMs}
      lines={worked.map((e) => ({ text: e.name, sets: e.sets.length, detail: e.kg > 0 ? `${kgText(e.kg)} kg` : `${Math.max(0, ...e.sets.map((set) => Number(set.reps) || 0))} reps` }))}
      record={records[0] ? { name: records[0], value: recordKg > 0 ? `${kgText(recordKg)} kg` : null } : null}
      wins={wins}
    />
  );

  if (!sheet) {
    return (
      <section aria-label="Resumen de la sesión" className="flex flex-col">
        {pager}
        {extraAction && <div className="mb-3">{extraAction}</div>}
        {share}
      </section>
    );
  }

  return (
    <section aria-label="Resumen de la sesión" className="flex max-h-full min-h-0 flex-col">
      {/* Barra de navegación de la hoja: «Listo» arriba a la derecha, como en iOS. */}
      <div className="flex h-11 shrink-0 items-center justify-between px-3">
        <span>{extraAction}</span>
        <button
          type="button"
          onClick={() => { void hapticTap(); onDone?.(); }}
          className="h-11 px-2 type-headline text-primary transition-opacity active:opacity-60"
        >
          Listo
        </button>
      </div>
      {/* Al terminar, solo las tarjetas: la vista previa de lo que se comparte y su botón. */}
      <Title className="shrink-0 px-5 pb-3 text-left type-title1">Entreno completado</Title>
      <Desc className="sr-only">{sessionTitle}. {dateLabel}</Desc>
      <div className="min-h-0 flex-1 overflow-y-auto px-4">{share}</div>
    </section>
  );
}
