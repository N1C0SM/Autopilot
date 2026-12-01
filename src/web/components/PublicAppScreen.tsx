import { useBrandPhotos } from "@/shared/lib/brandPhotos";
import { useState } from "react";
import { BookOpen, Check, ChevronDown, Crown, Dumbbell, Flame, Lock, Pause, Play, Timer, TrendingUp, UtensilsCrossed } from "lucide-react";
import ExerciseProgressChart from "@/app/components/dashboard/ExerciseProgressChart";
import { cn } from "@/shared/lib/utils";
import { previewExercises, previewHistory } from "@/web/components/previewData";
import { DEMO_ROUTINE, DEMO_SESSION } from "@/web/components/PublicPhone";

/**
 * Pantallas de ejemplo de la web pública, dibujadas como las de la app de hoy (Entrenar,
 * entreno en curso, Progreso y Nutrición Gratis). Datos de ejemplo aislados: nunca leen ni
 * escriben datos de ningún cliente. La gráfica es la real (`ExerciseProgressChart`).
 */

const card = "rounded-[22px] border border-border bg-card";

/** Progreso: título, pestañas en cápsula (Fuerza en dorado) y «Tu fuerza» con la gráfica real. */
export function PublicProgressScreen() {
  useBrandPhotos(); // repinta las fotos de marca cuando llega su URL actual
  return <div className="pb-4">
    <h2 className="type-large-title leading-tight">Progreso</h2>
    <div aria-hidden="true" className="mt-5 grid grid-cols-4 rounded-full bg-card p-1 type-footnote font-semibold">
      {["Fuerza", "Físico", "Récords", "Scan"].map((tab, i) => (
        <span key={tab} className={cn("flex h-9 items-center justify-center rounded-full", i === 0 ? "bg-primary text-primary-foreground" : "text-muted-foreground")}>{tab}</span>
      ))}
    </div>
    <p className="mt-6 type-title3">Tu fuerza</p>
    <div className={cn(card, "mt-3 p-4")}>
      <div className="flex items-center gap-3">
        <img src={previewExercises[0].image} alt="" loading="lazy" decoding="async" className="h-14 w-14 shrink-0 rounded-2xl bg-secondary object-cover" />
        <div className="min-w-0">
          <p className="truncate type-headline">Sentadilla goblet</p>
          <p className="type-footnote text-muted-foreground">Mejor marca</p>
          <p className="mt-1 whitespace-nowrap type-figure text-[34px] leading-none">20 kg × 10</p>
        </div>
      </div>
      <div className="mt-4 h-72"><ExerciseProgressChart exerciseName="Sentadilla goblet" history={previewHistory} metric="bestEstimated1RmKg" onMetricChange={() => undefined} compact /></div>
    </div>
    <p className="mt-4 type-footnote text-muted-foreground">Datos de ejemplo</p>
  </div>;
}

/** Entreno en curso (vista de lista por defecto): ejercicios numerados y la barra Pausar · tiempo · Finalizar. */
function ActiveWorkout({ done = 2 }: { done?: number }) {
  useBrandPhotos(); // repinta las fotos de marca cuando llega su URL actual
  const exercise = previewExercises[0];
  return <div className="flex h-full min-h-0 flex-col">
    <p className="flex items-center gap-1.5 type-subhead font-medium text-primary"><Dumbbell className="h-4 w-4" aria-hidden="true" />Entrenamiento en curso</p>
    <h2 className="mt-1 type-large-title leading-tight">{DEMO_SESSION.title}</h2>
    <p className="mt-1 type-subhead tabular-nums text-muted-foreground">{`${DEMO_SESSION.exercises} ejercicios · ${done} de ${DEMO_SESSION.series} series`}</p>
    <div className="mt-4 flex items-center gap-3">
      <span className="h-1.5 flex-1 overflow-hidden rounded-full bg-secondary"><span className="block h-full rounded-full bg-primary transition-[width] duration-300" style={{ width: `${(done / DEMO_SESSION.series) * 100}%` }} /></span>
      <span className="type-footnote tabular-nums text-muted-foreground">0/3 ejercicios</span>
    </div>
    <div className={cn(card, "mt-4 p-3")}>
      <div className="flex items-center gap-3">
        <span className="relative shrink-0">
          <img src={exercise.image} alt="" loading="lazy" decoding="async" className="h-12 w-12 rounded-2xl bg-secondary object-cover" />
          <span className="absolute -left-1.5 -top-1.5 flex h-5 w-5 items-center justify-center rounded-full bg-primary text-[11px] font-bold text-primary-foreground">1</span>
        </span>
        <div className="min-w-0 flex-1">
          <p className="truncate type-headline">{exercise.name}</p>
          <p className="type-footnote tabular-nums text-muted-foreground">{`${exercise.sets} series · ${exercise.reps} reps · 90 s`}</p>
        </div>
        <ChevronDown className="h-4 w-4 rotate-180 text-muted-foreground" aria-hidden="true" />
      </div>
      <div className="mt-3 grid grid-cols-[28px_44px_minmax(0,1fr)_minmax(0,1fr)_36px] items-center gap-2 px-1 type-caption2 text-muted-foreground"><span>Serie</span><span>Previa</span><span className="text-center">KG</span><span className="text-center">Reps</span><span /></div>
      {[0, 1, 2].map((i) => (
        <div key={i} className={cn("mt-1.5 grid grid-cols-[28px_44px_minmax(0,1fr)_minmax(0,1fr)_36px] items-center gap-2 rounded-2xl px-1 py-1", i === done && "ring-1 ring-primary/70")}>
          <span className={cn("text-center type-subhead tabular-nums", i === done ? "font-semibold text-primary" : "text-muted-foreground")}>{i + 1}</span>
          <span className="type-caption2 tabular-nums text-muted-foreground">18×10</span>
          <span className="rounded-xl bg-secondary py-2.5 text-center type-body tabular-nums">20</span>
          <span className="rounded-xl bg-secondary py-2.5 text-center type-body tabular-nums">{exercise.reps}</span>
          <span className={cn("mx-auto flex h-8 w-8 items-center justify-center rounded-full transition-[transform,background-color] duration-200", i < done ? "scale-100 bg-primary text-primary-foreground" : "scale-90 border border-foreground/30 text-muted-foreground")}><Check className="h-4 w-4" strokeWidth={3} aria-hidden="true" /></span>
        </div>
      ))}
    </div>
    {previewExercises.slice(1).map((ex, i) => (
      <div key={ex.name} className={cn(card, "mt-3 flex items-center gap-3 p-3")}>
        <span className="relative shrink-0">
          <img src={ex.image} alt="" loading="lazy" decoding="async" className="h-12 w-12 rounded-2xl bg-secondary object-cover" />
          <span className="absolute -left-1.5 -top-1.5 flex h-5 w-5 items-center justify-center rounded-full bg-secondary text-[11px] font-bold text-foreground">{i + 2}</span>
        </span>
        <div className="min-w-0 flex-1"><p className="truncate type-headline">{ex.name}</p><p className="type-footnote tabular-nums text-muted-foreground">{`${ex.sets} series · ${ex.reps} reps · ${ex.load}`}</p></div>
        <ChevronDown className="h-4 w-4 text-muted-foreground" aria-hidden="true" />
      </div>
    ))}
    <div aria-hidden="true" className="mt-auto pt-5">
      <div className="flex items-center gap-2 rounded-full border border-border bg-card p-1.5">
        <span className="flex h-11 items-center gap-1.5 rounded-full bg-secondary px-4 type-subhead font-semibold"><Pause className="h-4 w-4" />Pausar</span>
        <span className="flex-1 text-center text-[20px] font-bold tabular-nums">12:48</span>
        <span className="flex h-11 items-center rounded-full bg-primary px-5 type-subhead font-semibold text-primary-foreground">Finalizar</span>
      </div>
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
        <p className="text-xs font-semibold uppercase tracking-[0.16em] text-primary">Piloto automático</p>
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

/** `done`: series ya marcadas del primer ejercicio (la historia de la portada las marca con el scroll). */
export function PublicTrainingScreen({ active = false, done }: { active?: boolean; done?: number }) {
  return active ? <ActiveWorkout done={done} /> : <RoutineList />;
}

/** Tracker aislado para la landing: la misma estructura de series, sin datos ni escrituras de clientes. */
export function PublicLiveWorkoutScreen() {
  const rows = [
    { number: 1, weight: "34", reps: "8", status: "done" },
    { number: 2, weight: "36", reps: "8", status: "active" },
    { number: 3, weight: "36", reps: "8", status: "pending" },
  ] as const;
  const radius = 30;
  const circumference = 2 * Math.PI * radius;

  return (
    <section aria-label="Registro de press inclinado en directo" className="flex h-full flex-col px-4 pb-5 pt-3">
      <header className="mb-5">
        <p className="type-footnote font-medium text-primary">Entrenamiento en curso</p>
        <h2 className="mt-1 type-title3 leading-tight">Press inclinado con mancuernas</h2>
        <p className="mt-1 type-footnote tabular-nums text-muted-foreground">36 kg × 8 reps · Serie activa</p>
        <p className="mt-1 type-caption1 text-muted-foreground">Pecho · 3 series · descanso 2:30</p>
      </header>

      <div className="grid grid-cols-[44px_1fr_1fr_40px] gap-2 px-1 type-caption1 text-muted-foreground">
        <span>Serie</span><span className="text-center">KG</span><span className="text-center">Reps</span><span className="text-center">OK</span>
      </div>
      <ol aria-label="Series de press inclinado" className="mt-2 space-y-2">
        {rows.map((row) => (
          <li key={row.number} className={cn(
            "grid grid-cols-[44px_1fr_1fr_40px] items-center gap-2 rounded-card px-2 py-2",
            row.status === "done" && "bg-secondary/60 text-muted-foreground",
            row.status === "active" && "border border-primary/40 bg-card",
            row.status === "pending" && "bg-card text-muted-foreground",
          )}>
            <span className={cn("type-subhead tabular-nums", row.status === "active" && "font-semibold text-primary")}>{row.number}</span>
            <span className={cn("rounded-chip bg-background py-2 text-center type-body tabular-nums", row.status === "active" && "text-foreground")}>{row.weight}</span>
            <span className={cn("rounded-chip bg-background py-2 text-center type-body tabular-nums", row.status === "active" && "text-foreground")}>{row.reps}</span>
            <span className="mx-auto flex h-8 w-8 items-center justify-center">
              {row.status === "done" && <Check aria-label="Serie completada" className="h-4 w-4 text-primary" strokeWidth={2} />}
              {row.status === "active" && <span role="img" aria-label="Serie activa" className="h-2.5 w-2.5 rounded-full bg-primary animate-pulse-subtle" />}
            </span>
          </li>
        ))}
      </ol>

      <div className="mt-4 flex items-center justify-between rounded-card bg-card px-3 py-2.5">
        <span className="type-footnote text-muted-foreground">Esfuerzo</span>
        <span className="type-subhead font-semibold tabular-nums">RPE 8 <span className="text-muted-foreground">·</span> RIR 2</span>
      </div>

      <div className="mt-auto flex items-center justify-between gap-3 pt-5">
        <div className="relative flex h-[88px] w-[88px] shrink-0 items-center justify-center">
          <svg viewBox="0 0 72 72" className="absolute inset-0 h-full w-full -rotate-90" aria-hidden="true">
            <circle cx="36" cy="36" r={radius} fill="none" stroke="hsl(var(--border))" strokeWidth="2.5" />
            <circle cx="36" cy="36" r={radius} fill="none" stroke="hsl(var(--primary))" strokeWidth="2.5" strokeLinecap="round" strokeDasharray={`${circumference * 0.7} ${circumference * 0.3}`} className="animate-pulse-subtle" />
          </svg>
          <span className="text-center">
            <span className="block type-caption1 text-muted-foreground">Descanso</span>
            <span className="block type-title3 font-bold tabular-nums">01:45</span>
          </span>
        </div>
        <div className="min-w-0 flex-1">
          <div className="flex items-center gap-2 type-subhead font-semibold"><Timer aria-hidden="true" className="h-4 w-4 text-primary" />Tiempo de descanso</div>
          <div aria-label="Ajustar descanso" className="mt-2 flex gap-2">
            <span className="flex h-10 flex-1 items-center justify-center rounded-full bg-secondary type-footnote">−15 s</span>
            <span className="flex h-10 flex-1 items-center justify-center rounded-full bg-secondary type-footnote">+15 s</span>
          </div>
        </div>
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
  const circumference = 2 * Math.PI * 35;
  const target = progressionTargets[mode];

  return (
    <section aria-label="Descanso y sugerencia de progresión" className="grid gap-3 sm:grid-cols-[minmax(0,0.82fr)_minmax(0,1.18fr)]">
      <div className="flex items-center gap-4 rounded-[24px] border border-white/[0.06] bg-card/60 p-4 backdrop-blur-md sm:flex-col sm:items-center sm:justify-center sm:p-5">
        <div role="img" aria-label="Descanso de ejemplo: 1 minuto y 45 segundos" className="relative flex h-24 w-24 shrink-0 items-center justify-center">
          <svg viewBox="0 0 80 80" className="absolute inset-0 h-full w-full -rotate-90" aria-hidden="true">
            <circle cx="40" cy="40" r="35" fill="none" stroke="hsl(var(--border))" strokeWidth="3" />
            <circle cx="40" cy="40" r="35" fill="none" stroke="hsl(var(--primary))" strokeWidth="3" strokeLinecap="round" strokeDasharray={`${circumference * 0.72} ${circumference * 0.28}`} />
          </svg>
          <span className="text-center">
            <span className="block type-caption1 text-muted-foreground">Descanso</span>
            <span className="block type-title3 font-bold tabular-nums">01:45</span>
          </span>
        </div>
        <div className="min-w-0 sm:text-center">
          <p className="type-subhead font-semibold">Recupera entre series</p>
          <p className="mt-1 type-footnote leading-relaxed text-muted-foreground">El aro marca el descanso entre series.</p>
        </div>
      </div>

      <div className="rounded-[24px] border border-white/[0.06] bg-card/60 p-4 backdrop-blur-md sm:p-5">
        <div className="flex items-start gap-3">
          <span aria-hidden="true" className="flex h-10 w-10 shrink-0 items-center justify-center rounded-full bg-primary/10 text-primary">
            <TrendingUp className="h-5 w-5" />
          </span>
          <div className="min-w-0">
            <p className="type-footnote font-semibold text-primary">Sugerencia de progresión</p>
            <h3 className="mt-0.5 type-subhead font-semibold">Press inclinado con mancuernas</h3>
          </div>
        </div>
        <div className="mt-4 flex items-center justify-between gap-3 border-t border-border/60 pt-3">
          <span className="type-footnote text-muted-foreground">Último registro</span>
          <span className="type-subhead font-semibold tabular-nums">36 kg × 8</span>
        </div>
        <div role="group" aria-label="Opciones de progresión" className="mt-4 grid grid-cols-2 gap-2">
          {([
            ["load", "+2,5 kg"],
            ["reps", "+1 rep"],
          ] as const).map(([key, label]) => (
            <button
              key={key}
              type="button"
              aria-pressed={mode === key}
              onClick={() => setMode(key)}
              className={cn("min-h-11 rounded-full px-3 type-footnote font-semibold transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring", mode === key ? "bg-primary text-primary-foreground" : "bg-secondary text-muted-foreground hover:text-foreground")}
            >
              {label}
            </button>
          ))}
        </div>
        <div aria-live="polite" className="mt-3 rounded-[18px] bg-background p-4">
          <p className="type-footnote text-muted-foreground">Próxima sesión</p>
          <p className="mt-1 type-title3 font-bold tabular-nums">{target.value}</p>
          <p className="mt-1 type-footnote text-muted-foreground">{target.detail}</p>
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
