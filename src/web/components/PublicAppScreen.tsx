import { useBrandPhotos } from "@/shared/lib/brandPhotos";
import { useState } from "react";
import { BookOpen, Check, Crown, Flame, Lock, Pause, Play, UtensilsCrossed } from "lucide-react";
import ExerciseProgressChart from "@/app/components/dashboard/ExerciseProgressChart";
import { cn } from "@/shared/lib/utils";
import { previewExercises, previewHistory } from "@/web/components/previewData";
import { DEMO_ROUTINE, DEMO_SESSION } from "@/web/components/PublicPhone";

/**
 * Pantallas de ejemplo de la web pública, dibujadas como las de la app de hoy (Entrenar,
 * entreno en curso, Progreso y Nutrición Gratis). Datos de ejemplo aislados: nunca leen ni
 * escriben datos de ningún cliente. La gráfica es la real (`ExerciseProgressChart`).
 */

const card = "rounded-[12px] border border-border bg-card";

/** Progreso con el diseño de la app (rediseño 12-2026): cabecera condensada, pestañas con raya dorada y la gráfica real. */
export function PublicProgressScreen() {
  useBrandPhotos();
  return <div className="pb-4">
    <p className="type-kicker text-muted-foreground">Fuerza, físico y récords</p>
    <h2 className="mt-1 text-[30px] font-bold leading-[1.1] tracking-[-0.025em]">Progreso</h2>
    <div aria-hidden="true" className="mt-4 grid grid-cols-4 border-b border-border type-subhead">
      {["Fuerza", "Físico", "Récords", "Scan"].map((tab, i) => (
        <span key={tab} className={cn("relative flex h-10 items-center justify-center", i === 0 ? "font-semibold text-foreground after:absolute after:inset-x-2 after:bottom-[-1px] after:h-[2px] after:bg-primary" : "text-muted-foreground")}>{tab}</span>
      ))}
    </div>
    <p className="mt-5 type-kicker text-muted-foreground">Tu fuerza</p>
    <div className="mt-3 border-t border-border pt-4">
      <div className="flex items-center gap-3">
        <img src={previewExercises[0].image} alt="" loading="lazy" decoding="async" className="h-14 w-14 shrink-0 rounded-[10px] bg-secondary object-cover" />
        <div className="min-w-0">
          <p className="truncate text-[17px] font-semibold leading-tight">Sentadilla goblet</p>
          <p className="mt-1 type-kicker text-muted-foreground">Mejor marca</p>
          <p className="mt-1 whitespace-nowrap type-figure text-[27px] leading-none">20 kg × 10</p>
        </div>
      </div>
      <div className="mt-4 h-72"><ExerciseProgressChart exerciseName="Sentadilla goblet" history={previewHistory} metric="bestEstimated1RmKg" onMetricChange={() => undefined} compact /></div>
    </div>
    <p className="mt-4 type-footnote text-muted-foreground">Datos de ejemplo</p>
  </div>;
}

/** Entreno en curso como el tracker de la app (rediseño 12-2026): tira de números, foto, nombre condensado, series entre filos y una sola barra abajo. */
function ActiveWorkout({ done = 2 }: { done?: number }) {
  useBrandPhotos();
  const exercise = previewExercises[0];
  return <div className="flex h-full min-h-0 flex-col px-4">
    <div aria-hidden="true" className="flex gap-1">
      {[1, 2, 3].map((n) => <span key={n} className={cn("relative flex h-10 w-10 items-center justify-center font-figure text-[14px] font-bold", n === 1 ? "text-foreground" : "text-muted-foreground")}>{n}{n === 1 && <span className="absolute bottom-0 h-[2px] w-5 bg-primary" />}</span>)}
    </div>
    <img src={exercise.image} alt="" loading="lazy" decoding="async" className="mt-2 aspect-[16/10] w-full rounded-sheet bg-card object-cover" />
    <h2 className="mt-4 text-[26px] font-bold leading-[1.1] tracking-[-0.022em]">{exercise.name}</h2>
    <p className="mt-1 type-footnote tabular-nums text-muted-foreground">{`${exercise.sets} series · ${exercise.reps} reps · 90 s`}</p>
    <p aria-hidden="true" className="mt-2 flex gap-5 type-kicker text-foreground/85"><span>Técnica</span><span>Cambiar</span><span>Superserie</span></p>
    <div className="mt-3 grid grid-cols-[28px_44px_minmax(0,1fr)_minmax(0,1fr)_34px] items-center gap-2 px-1 pb-1.5 type-caption2 text-muted-foreground"><span className="text-center">Serie</span><span>Previa</span><span className="text-center">kg</span><span className="text-center">Reps</span><span /></div>
    <div className="border-t border-border">
    {[0, 1, 2].map((i) => (
      <div key={i} className={cn("relative grid grid-cols-[28px_44px_minmax(0,1fr)_minmax(0,1fr)_34px] items-center gap-2 border-b border-border px-1 py-1.5", i < done && "bg-primary/[0.07]")}>
        {i === done && <span aria-hidden="true" className="absolute inset-y-1.5 left-0 w-[2px] bg-primary" />}
        <span className={cn("text-center font-figure text-[11px] font-bold tabular-nums", i === done ? "text-primary" : "text-muted-foreground")}>{i + 1}</span>
        <span className="type-caption2 tabular-nums text-muted-foreground">18×10</span>
        <span className={cn("rounded-[8px] py-2 text-center font-figure text-[13px] font-bold tabular-nums", i < done ? "bg-transparent" : "bg-secondary")}>20</span>
        <span className={cn("rounded-[8px] py-2 text-center font-figure text-[13px] font-bold tabular-nums", i < done ? "bg-transparent" : "bg-secondary")}>{exercise.reps}</span>
        <span className={cn("mx-auto flex h-7 w-7 items-center justify-center rounded-[7px] transition-colors duration-200", i < done ? "bg-primary text-primary-foreground" : "bg-secondary text-muted-foreground")}><Check className="h-4 w-4" strokeWidth={3} aria-hidden="true" /></span>
      </div>
    ))}
    </div>
    <p className="mt-2 type-subhead font-semibold text-primary">+ Añadir serie</p>
    <div aria-hidden="true" className="-mx-4 mt-auto flex items-center gap-3 border-t border-border px-4 pb-6 pt-3">
      <Pause className="h-5 w-5 fill-current" />
      <span className="flex-1"><span className="block font-figure text-[22px] font-bold leading-none tabular-nums">12:48</span><span className="type-footnote tabular-nums text-muted-foreground">{`${done} de ${DEMO_SESSION.series} series`}</span></span>
      <span className="btn-gold flex h-11 items-center rounded-[10px] bg-primary px-5 type-subhead font-semibold text-primary-foreground">Finalizar</span>
    </div>
  </div>;
}

/** Entrenar: modo del plan arriba, lo hecho esta semana y las sesiones en orden; la siguiente, abierta. */
function RoutineList() {
  useBrandPhotos(); // repinta las fotos de marca cuando llega su URL actual
  const nextIndex = DEMO_ROUTINE.findIndex((session) => !session.done);
  return <div className="pb-4">
    <h2 className="type-large-title leading-tight">Entrenar</h2>
    <p className="mt-1 type-subhead text-muted-foreground">Tus sesiones en orden. Hazlas el día que te venga bien.</p>
    <div className="mt-5 flex items-center gap-3 rounded-[22px] bg-card py-3.5 pl-5 pr-3">
      <div className="min-w-0 flex-1">
        <p className="type-kicker text-primary">Piloto automático</p>
        <p className="mt-1 truncate type-subhead text-muted-foreground">Preparada por Autopilot.</p>
      </div>
      <span aria-hidden="true" className="flex shrink-0 items-center gap-1 text-primary">
        <Play className="h-5 w-5" strokeWidth={1.75} /><BookOpen className="ml-3 h-5 w-5" strokeWidth={1.75} /><span className="ml-3 type-subhead font-semibold">Editar</span>
      </span>
    </div>
    <div className="mt-5 flex items-center gap-3">
      <div aria-hidden="true" className="flex flex-1 gap-1.5">{DEMO_ROUTINE.map((s) => <span key={s.name} className={cn("h-1.5 flex-1 rounded-full", s.done ? "bg-primary" : "bg-secondary")} />)}</div>
      <span className="shrink-0 type-footnote tabular-nums text-muted-foreground">{`${DEMO_ROUTINE.filter((s) => s.done).length} de ${DEMO_ROUTINE.length} esta semana`}</span>
    </div>
    <ul className="mt-5 space-y-3">
      {DEMO_ROUTINE.map((session, i) => (
        <li key={session.name} className="space-y-3">
          <div className={cn("flex min-h-[80px] items-center gap-3.5 rounded-[22px] border bg-card p-3 pr-4", i === nextIndex ? "border-primary/60" : "border-border")}>
            <img src={previewExercises[i % previewExercises.length].image} alt="" loading="lazy" decoding="async" className="h-14 w-14 shrink-0 rounded-2xl bg-secondary object-cover" />
            <span className="min-w-0 flex-1">
              <span className="flex items-center gap-1.5 type-footnote font-medium text-muted-foreground">
                {`Sesión ${i + 1}`}
                {session.done ? <span className="inline-flex items-center gap-0.5 text-success">· <Check className="h-3.5 w-3.5" strokeWidth={2.5} aria-hidden="true" />Hecha</span>
                  : i === nextIndex ? <span className="text-primary">· Siguiente</span> : null}
              </span>
              <span className="mt-0.5 block truncate type-headline">{session.name}</span>
              <span className="mt-0.5 block type-footnote tabular-nums text-muted-foreground">{i === nextIndex ? `${DEMO_SESSION.exercises} ejercicios · ${DEMO_SESSION.series} series` : "4 ejercicios · 12 series"}</span>
            </span>
          </div>
          {i === nextIndex && <>
            <span className="flex h-[50px] w-full items-center justify-center rounded-full bg-primary type-headline text-primary-foreground">Empezar sesión</span>
            <div className="overflow-hidden rounded-[22px] bg-card">{previewExercises.map((ex) => (
              <div key={ex.name} className="flex items-center gap-3 border-b border-border/60 p-3 last:border-0">
                <img src={ex.image} alt="" loading="lazy" decoding="async" className="h-11 w-11 shrink-0 rounded-xl bg-secondary object-cover" />
                <div className="min-w-0 flex-1"><p className="truncate type-subhead font-semibold">{ex.name}</p><p className="type-footnote text-muted-foreground">90 s</p></div>
                <span className="type-subhead tabular-nums text-muted-foreground">{`${ex.sets} × ${ex.reps}`}</span>
              </div>
            ))}</div>
          </>}
        </li>
      ))}
    </ul>
  </div>;
}

/** Exercise library preview for the public iPhone mockup; static isolated examples only. */
export function PublicExerciseLibraryScreen() {
  useBrandPhotos();
  return <div className="pb-4">
    <p className="type-kicker text-muted-foreground">Biblioteca</p>
    <h2 className="mt-1 text-[30px] font-bold leading-[1.1] tracking-[-0.025em]">Ejercicios</h2>
    <p className="mt-2 type-subhead text-muted-foreground">Fotos y nombres para consultar cada movimiento.</p>
    <ul className="mt-5 divide-y divide-border overflow-hidden rounded-[22px] bg-card">
      {previewExercises.map((exercise) => <li key={exercise.name} className="flex min-h-[76px] items-center gap-3 p-3">
        <img src={exercise.image} alt="" loading="lazy" decoding="async" className="h-12 w-12 shrink-0 rounded-xl bg-secondary object-cover" />
        <span className="min-w-0 flex-1 truncate type-subhead font-semibold">{exercise.name}</span>
      </li>)}
    </ul>
    <p className="mt-3 type-footnote text-muted-foreground">Ejercicios de ejemplo</p>
  </div>;
}

/** `done`: series ya marcadas del primer ejercicio (la historia de la portada las marca con el scroll). */
export function PublicTrainingScreen({ active = false, done }: { active?: boolean; done?: number }) {
  return active ? <ActiveWorkout done={done} /> : <RoutineList />;
}

/** Tracker aislado para la landing con el diseño de la app (rediseño 12-2026), sin datos ni escrituras de clientes. */
export function PublicLiveWorkoutScreen() {
  const rows = [
    { number: 1, weight: "34", reps: "8", status: "done" },
    { number: 2, weight: "36", reps: "8", status: "active" },
    { number: 3, weight: "36", reps: "8", status: "pending" },
  ] as const;
  return (
    <section aria-label="Registro de press inclinado en directo" className="flex h-full flex-col px-4 pt-3">
      <div aria-hidden="true" className="flex gap-1">
        {[1, 2, 3, 4].map((n) => <span key={n} className={cn("relative flex h-10 w-10 items-center justify-center font-figure text-[14px] font-bold", n === 1 ? "text-foreground" : "text-muted-foreground")}>{n}{n === 1 && <span className="absolute bottom-0 h-[2px] w-5 bg-primary" />}</span>)}
      </div>
      <header className="mt-3">
        <h2 className="text-[26px] font-bold leading-[1.1] tracking-[-0.022em]">Press inclinado con mancuernas</h2>
        <p className="mt-1 type-footnote tabular-nums text-muted-foreground">Pecho · 3 series · 8 reps · 2:30</p>
        <p aria-hidden="true" className="mt-2 flex gap-5 type-kicker text-foreground/85"><span>Técnica</span><span>Cambiar</span><span>Superserie</span></p>
      </header>
      <div className="mt-4 grid grid-cols-[36px_1fr_1fr_36px] gap-2 px-1 pb-1.5 type-caption1 text-muted-foreground">
        <span className="text-center">Serie</span><span className="text-center">kg</span><span className="text-center">Reps</span><span />
      </div>
      <ol aria-label="Series de press inclinado" className="border-t border-border">
        {rows.map((row) => (
          <li key={row.number} className={cn("relative grid grid-cols-[36px_1fr_1fr_36px] items-center gap-2 border-b border-border px-1 py-2", row.status === "done" && "bg-primary/[0.07]")}>
            {row.status === "active" && <span aria-hidden="true" className="absolute inset-y-2 left-0 w-[2px] bg-primary" />}
            <span className={cn("text-center font-figure text-[13px] font-bold tabular-nums", row.status === "active" ? "text-primary" : "text-muted-foreground")}>{row.number}</span>
            <span className={cn("rounded-[8px] py-2 text-center font-figure text-[14px] font-bold tabular-nums", row.status === "done" ? "bg-transparent" : "bg-secondary")}>{row.weight}</span>
            <span className={cn("rounded-[8px] py-2 text-center font-figure text-[14px] font-bold tabular-nums", row.status === "done" ? "bg-transparent" : "bg-secondary")}>{row.reps}</span>
            <span className={cn("mx-auto flex h-7 w-7 items-center justify-center rounded-[7px]", row.status === "done" ? "bg-primary text-primary-foreground" : "bg-secondary text-muted-foreground")}>
              <Check aria-label={row.status === "done" ? "Serie completada" : undefined} className="h-4 w-4" strokeWidth={3} />
            </span>
          </li>
        ))}
      </ol>
      <p className="mt-2 type-subhead font-semibold text-primary">+ Añadir serie</p>
      <div aria-hidden="true" className="-mx-4 mt-auto flex items-center gap-3 border-t border-border px-4 pb-6 pt-3">
        <Pause className="h-5 w-5 fill-current" />
        <span className="min-w-0 flex-1">
          <span className="block font-figure text-[26px] font-bold leading-none text-primary tabular-nums">1:45</span>
          <span className="mt-2 block h-[2px] bg-border"><span className="block h-full w-[70%] bg-primary" /></span>
        </span>
        <span className="type-subhead font-semibold">Saltar</span>
        <span className="btn-gold flex h-11 items-center rounded-[10px] bg-primary px-4 type-subhead font-semibold text-primary-foreground">Finalizar</span>
      </div>
    </section>
  );
}

const progressionTargets = {
  load: { value: "38,5 kg × 8", detail: "+2,5 kg con las mismas repeticiones." },
  reps: { value: "36 kg × 9", detail: "+1 repetición con la misma carga." },
} as const;

/** Descanso y progresión de ejemplo, sin temporizador real ni datos de clientes. */
export function PublicRestProgressionScreen() {
  const [mode, setMode] = useState<keyof typeof progressionTargets>("load");
  const target = progressionTargets[mode];
  // Rediseño 12-2026: como el tracker de la app (cuenta atrás condensada con su barra fina) y la
  // sugerencia entre filos, con la raya dorada en la opción elegida.
  return (
    <section aria-label="Descanso y sugerencia de progresión" className="grid gap-8 sm:grid-cols-[minmax(0,0.82fr)_minmax(0,1.18fr)]">
      <div className="surface-card p-5">
        <div role="img" aria-label="Descanso de ejemplo: 1 minuto y 45 segundos" className="flex items-baseline gap-2">
          <span className="font-figure text-[45px] font-bold leading-none tabular-nums text-primary">01:45</span>
          <span className="type-kicker text-muted-foreground">Descanso</span>
        </div>
        <div aria-hidden="true" className="mt-3 h-[2px] bg-border"><div className="h-full w-[72%] bg-primary" /></div>
        <p className="mt-4 type-subhead font-semibold">Recupera entre series</p>
        <p className="mt-1 type-footnote leading-relaxed text-muted-foreground">La barra marca el descanso entre series.</p>
      </div>

      <div className="surface-card p-5">
        <p className="type-kicker text-primary">Sugerencia de progresión</p>
        <h3 className="mt-1 type-poster text-[21px]">Press inclinado con mancuernas</h3>
        <div className="mt-4 flex items-center justify-between gap-3 border-t border-border pt-3">
          <span className="type-kicker text-muted-foreground">Último registro</span>
          <span className="font-figure text-[18px] font-bold tabular-nums">36 kg × 8</span>
        </div>
        <div role="group" aria-label="Opciones de progresión" className="mt-3 flex gap-6 border-b border-border">
          {([
            ["load", "+2,5 kg"],
            ["reps", "+1 rep"],
          ] as const).map(([key, label]) => (
            <button
              key={key}
              type="button"
              aria-pressed={mode === key}
              onClick={() => setMode(key)}
              className={cn("relative min-h-11 type-subhead transition-colors after:absolute after:inset-x-0 after:bottom-[-1px] after:h-[2px] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring", mode === key ? "font-semibold text-foreground after:bg-primary" : "font-medium text-muted-foreground after:bg-transparent hover:text-foreground")}
            >
              {label}
            </button>
          ))}
        </div>
        <div aria-live="polite" className="mt-4 flex gap-3.5">
          <span aria-hidden="true" className="w-[2px] shrink-0 bg-primary" />
          <div>
            <p className="type-kicker text-primary">Próxima sesión</p>
            <p className="mt-1 font-figure text-[26px] font-bold leading-none tabular-nums">{target.value}</p>
            <p className="mt-1 type-footnote text-muted-foreground">{target.detail}</p>
          </div>
        </div>
      </div>
    </section>
  );
}

/** Nutrición en Gratis: calorías y macros del cálculo inicial y, debajo, lo que añade Plus. */
export function PublicBasicNutrition({ plus = true, plusName = "Plus" }: { plus?: boolean; plusName?: string }) {
  const macros = [{ label: "Proteína", value: 150, dot: "bg-primary" }, { label: "Carbohidratos", value: 260, dot: "bg-primary/60" }, { label: "Grasas", value: 70, dot: "bg-primary/30" }];
  return <section className="space-y-7 pb-4">
    <div>
      <h2 className="type-large-title leading-tight">Nutrición</h2>
      <p className="mt-1 type-subhead text-muted-foreground">Plan de alimentación básico.</p>
    </div>
    <div className={cn(card, "p-5")}>
      <div className="flex items-center gap-4">
        <span className="min-w-0 flex-1">
          <span className="flex items-center gap-1.5 whitespace-nowrap type-footnote text-muted-foreground"><Flame aria-hidden="true" className="h-4 w-4 shrink-0 fill-primary text-primary" strokeWidth={1.75} />Calorías diarias</span>
          <span className="block whitespace-nowrap text-[28px] font-bold leading-tight tracking-tight tabular-nums">2.300<span className="ml-1 text-[17px] font-semibold">kcal</span></span>
        </span>
        <ul aria-label="Macros del día" className="shrink-0 space-y-1.5 border-l border-border pl-4">
          {macros.map((m) => <li key={m.label} className="flex items-center gap-2 type-footnote"><span aria-hidden="true" className={`h-2 w-2 shrink-0 rounded-full ${m.dot}`} /><span className="text-muted-foreground">{m.label}</span><span className="ml-auto pl-3 font-semibold tabular-nums">{m.value} g</span></li>)}
        </ul>
      </div>
      <p className="mt-4 border-t border-border pt-3 type-caption1 text-muted-foreground">Estimación inicial según tus datos y objetivo. No sustituye una valoración nutricional individual.</p>
    </div>
    {plus && <div>
      <h3 className="type-title3">{`Más en ${plusName}`}</h3>
      <div className={cn(card, "mt-3 flex items-center gap-3.5 p-4")}>
        <UtensilsCrossed className="h-6 w-6 shrink-0 text-muted-foreground" strokeWidth={1.5} aria-hidden="true" />
        <span className="min-w-0 flex-1"><span className="block type-headline">Comidas de cada día</span><span className="block type-footnote text-muted-foreground">Ajustadas a tus macros y a lo que te gusta.</span></span>
        <Lock className="h-5 w-5 shrink-0 text-primary" strokeWidth={1.75} aria-hidden="true" />
      </div>
      <div className="mt-3 flex h-12 items-center gap-2 rounded-full border border-primary/60 px-5 type-headline text-primary"><Crown className="h-5 w-5" strokeWidth={1.75} aria-hidden="true" />{`Descubre Autopilot ${plusName}`}</div>
    </div>}
  </section>;
}
