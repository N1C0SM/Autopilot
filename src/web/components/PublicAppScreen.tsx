import { useState, type ReactNode } from "react";
import { Check, Lock, UtensilsCrossed } from "lucide-react";
import { FigureRow, SessionCover } from "@/app/components/session/SessionCover";
import ExerciseProgressChart from "@/app/components/dashboard/ExerciseProgressChart";
import { cn } from "@/shared/lib/utils";
import { previewExercises, previewHistory } from "@/web/components/previewData";
import { DEMO_ROUTINE, DEMO_SESSION } from "@/web/components/PublicPhone";

/**
 * Pantallas de ejemplo de la web pública, dibujadas como las de la app de hoy (Entrenar,
 * entreno en curso, Progreso y Nutrición Gratis). Datos de ejemplo aislados: nunca leen ni
 * escriben datos de ningún cliente. La gráfica es la real (`ExerciseProgressChart`).
 */

const card = "rounded-media bg-card";

/** Progreso con el diseño de la app (rediseño 12-2026): cabecera condensada, pestañas con raya dorada y la gráfica real. */
export function PublicProgressScreen() {
  return <div className="pb-4">
    <h2 className="type-large-title">Aquí se ve tu esfuerzo</h2>
    <div aria-hidden="true" className="mt-4 grid grid-cols-4 rounded-full bg-secondary p-1 type-footnote">
      {["Fuerza", "Físico", "Récords", "Scan"].map((tab, i) => <span key={tab} className={cn("flex h-8 items-center justify-center rounded-full", i === 0 ? "bg-card font-semibold" : "text-muted-foreground")}>{tab}</span>)}
    </div>
    <div className="surface-card mt-4 p-4">
      <div className="flex items-center gap-3">
        <img src={previewExercises[0].image} alt="" loading="lazy" decoding="async" className="h-14 w-14 shrink-0 object-contain dark:brightness-[1.35]" />
        <div className="min-w-0">
          <p className="truncate type-headline">{previewExercises[0].name}</p>
          <p className="type-footnote text-muted-foreground">Mejor marca</p>
          <p className="whitespace-nowrap type-figure text-[24px] leading-tight">20 kg × 10</p>
        </div>
      </div>
      <div className="mt-4 h-72"><ExerciseProgressChart exerciseName={previewExercises[0].name} history={previewHistory} metric="bestEstimated1RmKg" onMetricChange={() => undefined} compact /></div>
    </div>
    <p className="mt-4 type-footnote text-muted-foreground">Datos de ejemplo</p>
  </div>;
}

const GRID = "grid grid-cols-[28px_minmax(0,1fr)_minmax(0,1fr)_36px] items-center gap-2 px-3";

/** El entreno activo de la app (`FocusViewer`): tramos, una tarjeta por ejercicio y «Después». */
function Tracker({ name, figure, line, rows, segments, footer }: { name: string; figure: string; line: string; rows: { kg: string; reps: string; done: boolean }[]; segments: number; footer: ReactNode }) {
  const current = rows.findIndex((row) => !row.done);
  const share = rows.filter((row) => row.done).length / rows.length;
  return <div className="flex h-full min-h-0 flex-col gap-3">
    <div className="flex items-center gap-1.5">
      {Array.from({ length: segments }, (_, i) => <span key={i} className="h-1.5 flex-1 overflow-hidden rounded-full bg-secondary">{i === 0 && <span className="block h-full rounded-full bg-primary transition-[width] duration-300" style={{ width: `${share * 100}%` }} />}</span>)}
      <span className="ml-2 type-footnote tabular-nums text-muted-foreground">{`1 de ${segments}`}</span>
    </div>
    <div className="surface-card overflow-hidden rounded-sheet pb-4">
      <img src={figure} alt="" loading="lazy" decoding="async" className="mx-auto h-[170px] w-full object-contain p-3 dark:brightness-[1.35]" />
      <h2 className="px-4 type-title2">{name}</h2>
      <p className="px-4 type-subhead tabular-nums text-muted-foreground">{line}</p>
      <div className={cn(GRID, "mt-3 pb-1 type-caption1 text-muted-foreground")}><span>Serie</span><span className="text-center">kg</span><span className="text-center">Reps</span><span /></div>
      <ol>
        {rows.map((row, i) => (
          <li key={i} className={cn(GRID, "min-h-[48px]", row.done ? "bg-primary/15" : i === current && "bg-foreground/[0.04]")}>
            <span className="text-center type-footnote tabular-nums text-muted-foreground">{i + 1}</span>
            <span className="text-center type-headline tabular-nums">{row.kg}</span>
            <span className="text-center type-headline tabular-nums">{row.reps}</span>
            <span className={cn("mx-auto grid h-8 w-8 place-items-center rounded-full transition-colors duration-200", row.done ? "bg-primary text-primary-foreground" : "bg-secondary text-muted-foreground")}><Check aria-label={row.done ? "Serie completada" : undefined} className="h-4 w-4" strokeWidth={3} /></span>
          </li>
        ))}
      </ol>
      <span className="mx-4 mt-3 flex h-10 items-center justify-center rounded-full bg-secondary type-subhead font-semibold">Añadir serie</span>
    </div>
    {footer}
  </div>;
}

function ActiveWorkout({ done = 2 }: { done?: number }) {
  const exercise = previewExercises[0];
  return <Tracker name={exercise.name} figure={exercise.image} line={`${exercise.sets} series · ${exercise.reps} reps · 90 s`} segments={DEMO_SESSION.exercises}
    rows={[0, 1, 2].map((i) => ({ kg: "20", reps: String(exercise.reps), done: i < done }))}
    footer={<FigureRow caption="Después" title={previewExercises[1].name} trailing={`${previewExercises[1].sets} × ${previewExercises[1].reps}`} exercises={[previewExercises[1].name]} />} />;
}

/** Entreno: una portada por sesión, como en la app. */
function RoutineList() {
  const next = DEMO_ROUTINE.findIndex((session) => !session.done);
  return <div className="pb-4">
    <h2 className="type-large-title">¿Qué entrenamos?</h2>
    <p className="mt-0.5 type-subhead text-muted-foreground">Elige una o crea la tuya.</p>
    <ul className="mt-5 space-y-3">
      {DEMO_ROUTINE.map((session, i) => (
        <li key={session.name}>
          <SessionCover size="row" heading="p" name={session.name} line={`3 ejercicios · ≈ ${DEMO_SESSION.minutes} min`} exercises={[session.figure]} done={session.done}>
            <span className={cn("inline-flex h-10 items-center rounded-full px-5 type-subhead font-semibold", i === next ? "bg-primary text-primary-foreground" : "bg-secondary")}>Empezar</span>
          </SessionCover>
        </li>
      ))}
    </ul>
  </div>;
}

/** Exercise library preview for the public iPhone mockup; static isolated examples only. */
export function PublicExerciseLibraryScreen() {
  return <div className="pb-4">
    <h2 className="type-large-title">Ejercicios</h2>
    <p className="mt-0.5 type-subhead text-muted-foreground">Cómo se hace cada movimiento.</p>
    <ul className="mt-5 divide-y divide-border overflow-hidden rounded-[22px] bg-card">
      {previewExercises.map((exercise) => <li key={exercise.name} className="flex min-h-[76px] items-center gap-3 p-3">
        <img src={exercise.image} alt="" loading="lazy" decoding="async" className="h-14 w-14 shrink-0 object-contain dark:brightness-[1.35]" />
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
  return (
    <section aria-label="Registro de press inclinado en directo" className="h-full px-4 pt-3">
      <Tracker name="Press inclinado con mancuernas" figure="/figuras/poster/press-inclinado-mancuernas.webp" line="3 series · 8 reps · 2:30" segments={4}
        rows={[{ kg: "34", reps: "8", done: true }, { kg: "36", reps: "8", done: false }, { kg: "36", reps: "8", done: false }]}
        footer={<div className="surface-card flex items-center gap-3 rounded-full px-5 py-3"><span className="flex-1"><span className="block type-caption1 text-muted-foreground">Descanso</span><span className="type-figure text-[22px] tabular-nums">1:45</span></span><span className="type-subhead font-semibold">Saltar</span></div>} />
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
  const macros = [{ label: "Proteína", value: 150, dot: "bg-primary" }, { label: "Carbohidratos", value: 260, dot: "bg-foreground/75" }, { label: "Grasas", value: 70, dot: "bg-foreground/25" }];
  return <section className="space-y-7 pb-4">
    <div>
      <h2 className="type-large-title">¿Qué comemos hoy?</h2>
      <p className="mt-1 type-subhead text-muted-foreground">Lo tienes todo aquí.</p>
    </div>
    <div className={cn(card, "p-5")}>
      <div className="flex items-center gap-4">
        <span className="min-w-0 flex-1">
          <span className="flex items-center gap-1.5 whitespace-nowrap type-footnote text-muted-foreground">Calorías diarias</span>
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
        <Lock className="h-5 w-5 shrink-0 text-muted-foreground" strokeWidth={1.75} aria-hidden="true" />
      </div>
      <div className="btn-gold mt-3 flex h-12 items-center justify-center rounded-full bg-primary type-headline text-primary-foreground">{`Ver Autopilot ${plusName}`}</div>
    </div>}
  </section>;
}
