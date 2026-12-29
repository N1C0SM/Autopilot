import { dayKcal } from "@/shared/lib/dayKcal";
import { readMealsDone as readMealsDoneFor } from "@/shared/lib/mealsDone";
import { useCallback, useEffect, useRef, useState, type ReactNode, type MouseEvent, type TouchEvent } from "react";
import { CalendarDays, Camera, ChevronRight, Clock, Dumbbell, Flame, Play, Sparkles, Utensils } from "lucide-react";
import { Button } from "@/shared/components/ui/button";
import { EmptyState } from "@/shared/components/ui/empty-state";
import { supabase } from "@/shared/integrations/supabase/client";
import type { DayPlan } from "@/shared/types/training";
import type { UserSection } from "@/app/components/UserSidebar";
import { formatTrainingTitle } from "@/shared/lib/trainingDisplay";
import { hapticSelection, hapticTap } from "@/shared/lib/native";
import { nutritionMacroError } from "@/shared/lib/nutritionValidation";
import { groupedInt } from "@/shared/lib/workoutSummaryFormat";
import { cn } from "@/shared/lib/utils";
import { readActiveWorkout, isActiveWorkoutToday, ACTIVE_WORKOUT_EVENT, type ActiveWorkout } from "@/shared/lib/activeWorkout";
import { discardActiveWorkout } from "@/shared/lib/discardWorkout";
import { useIsMobile } from "@/shared/hooks/use-mobile";
import { useExerciseMetadata } from "@/shared/hooks/useExerciseMetadata";
import { nextPendingSession, routineSessions, ROUTINE_KEYS } from "@/shared/lib/routineOrder";
import { ProgressPanel } from "@/app/components/progress/ProgressPanel";
import ResponsiveSheet from "@/app/components/dashboard/ResponsiveSheet";
import { lastSession, useTrainingGlance, type TrainingGlance } from "@/shared/hooks/useTrainingGlance";
import GreetingHeader from "@/app/components/dashboard/GreetingHeader";
import PlusSheet from "@/app/components/dashboard/PlusSheet";
import { homeGreeting, plusStep, type HomeMoment } from "@/shared/lib/greetings";
import { ExerciseThumb } from "@/app/components/ExerciseMedia";
import { FigureRow, SessionCover } from "@/app/components/session/SessionCover";
import { prefetchMedia } from "@/app/components/ExerciseLoop";
import { todayMedia } from "@/shared/lib/mediaPrefetch";
import { beginFirstImage } from "@/shared/lib/mediaTiming";
import { ListGroup, ListRow } from "@/shared/components/ui/list";
// Músculos y duración de la sesión: la misma regla que Entrenar (`sessionSummary.ts`).
import { countLabel as plural, estimateMinutes } from "@/shared/lib/sessionSummary";

interface Macros {
  protein: number;
  carbs: number;
  fats: number;
  calories?: number;
}

interface Meal {
  name: string;
  description: string;
}

interface Props {
  dayPlans: DayPlan[];
  meals?: Meal[];
  userId?: string;
  hasPlan?: boolean;
  preparingRoutine?: boolean;
  onPrepareRoutine?: () => void;
  /** Navegación del panel (Nutrición y Progreso). */
  onNavigate: (section: UserSection, day?: string) => void;
  /** Empieza la sesión indicada (su clave `day`): cualquier sesión se hace cualquier día. */
  onStartWorkout?: (day: string) => void;
  /** Marca una actividad como hecha en la fecha local. */
  onCompleteActivity?: (day: string) => Promise<boolean>;
  onResumeWorkout?: () => void;
  /** «Ver plan» y la cifra de Sesiones: abre Entrenar (la rutina con lo hecho esta semana). */
  onOpenPlan?: () => void;
  /** «Editar plan» en la tarjeta de un plan sin sesiones: abre el editor de la rutina. */
  onEditRoutine?: () => void;
  /** Acceso directo de Hoy al Escáner corporal. */
  onOpenScan?: () => void;
  profileName?: string;
  /** Sin Plus y con la compra disponible: abre el pago desde la fila de Hoy. */
  onUpgrade?: () => void | Promise<void>;
  macros?: Macros | null;
  completedThisWeek?: number;
  /** Sesiones de la rutina (su clave `day`) hechas esta semana. */
  completedDays?: string[];
  completedToday?: boolean;
  /** Fechas locales (AAAA-MM-DD) de esta semana con algún entreno o actividad hecha: el punto de cada día. */
  trainedDates?: string[];
  /** Qué sesiones (`day_label`) se hicieron cada fecha de esta semana: la tarjeta de un día pasado. */
  doneByDate?: Record<string, string[]>;
  nutrition?: boolean;
}

const WEEKDAYS = [["L", "lunes"], ["M", "martes"], ["X", "miércoles"], ["J", "jueves"], ["V", "viernes"], ["S", "sábado"], ["D", "domingo"]] as const;
const localDate = (date: Date) =>
  `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, "0")}-${String(date.getDate()).padStart(2, "0")}`;
const capitalized = (text: string) => text.charAt(0).toLocaleUpperCase("es") + text.slice(1);

interface WeekDay {
  letter: string;
  name: string;
  day: number;
  /** Fecha local AAAA-MM-DD. */
  key: string;
  /** 0 = lunes … 6 = domingo. */
  index: number;
  /** Clave de la sesión de ese día en el plan (`DayPlan.day`: «Lunes»…«Domingo»). */
  planKey: string;
  isToday: boolean;
}

/** La semana en curso, de lunes a domingo (como `weekDays` en `HomeView.swift`). */
const weekDays = (now: Date): WeekDay[] => {
  const monday = new Date(now.getFullYear(), now.getMonth(), now.getDate() - ((now.getDay() + 6) % 7));
  const today = localDate(now);
  return WEEKDAYS.map(([letter, name], index) => {
    const date = new Date(monday.getFullYear(), monday.getMonth(), monday.getDate() + index);
    return { letter, name, day: date.getDate(), key: localDate(date), index, planKey: ROUTINE_KEYS[index], isToday: localDate(date) === today };
  });
};

/** «Hoy», «Ayer», «Mañana» o «Lunes 24»: el título del día elegido (como `dayTitle` en la app). */
const dayTitle = (day: WeekDay, todayIndex: number) =>
  day.isToday ? "Hoy" : day.index === todayIndex - 1 ? "Ayer" : day.index === todayIndex + 1 ? "Mañana" : `${capitalized(day.name)} ${day.day}`;
/** «hoy», «ayer», «mañana» o «el lunes 24», para las frases («Completado el lunes 24»). */
const dayPhrase = (day: WeekDay, todayIndex: number) =>
  day.isToday ? "hoy" : day.index === todayIndex - 1 ? "ayer" : day.index === todayIndex + 1 ? "mañana" : `el ${day.name} ${day.day}`;
/** «Sesión de hoy», «Sesión del lunes 24». */
const ofDay = (day: WeekDay, todayIndex: number) => {
  const phrase = dayPhrase(day, todayIndex);
  return phrase.startsWith("el ") ? `del ${phrase.slice(3)}` : `de ${phrase}`;
};

/** Cómo se llama la sesión: «Push» y no «Push Pull Legs» (`sessionName` en la app). */
const planName = (plan: DayPlan) => plan.day_title?.trim() || planTitle(plan).split(" · ")[0];
const planTitle = (plan: DayPlan) =>
  plan.type === "gimnasio"
    ? formatTrainingTitle(plan.routine_name, plan.muscle_focus) || "Entrenamiento de fuerza"
    : plan.sport || "Actividad";

/** Lo que dice la tarjeta del día elegido. Es `DayCard` en `HomeView.swift`. */
type DayCard =
  | { kind: "starter" }
  | { kind: "empty" }
  | { kind: "rest"; title: string; line: string }
  | { kind: "trained"; line: string }
  | { kind: "session"; plan: DayPlan; status: "start" | "resume" | "done"; doneOn?: string; detail?: string };

const HomeOverview = ({
  dayPlans,
  meals = [],
  userId,
  hasPlan = true,
  preparingRoutine = false,
  onPrepareRoutine,
  onNavigate,
  onStartWorkout,
  onCompleteActivity,
  onResumeWorkout,
  onOpenPlan,
  onEditRoutine,
  onOpenScan,
  macros,
  completedDays = [],
  completedToday = false,
  trainedDates = [],
  profileName,
  onUpgrade,
  doneByDate = {},
  nutrition = true,
}: Props) => {
  const [activeWorkout, setActiveWorkout] = useState<ActiveWorkout | null>(() => userId ? readActiveWorkout(userId) : null);
  useEffect(() => {
    const refresh = () => setActiveWorkout(userId ? readActiveWorkout(userId) : null);
    refresh();
    window.addEventListener(ACTIVE_WORKOUT_EVENT, refresh);
    window.addEventListener("storage", refresh);
    return () => {
      window.removeEventListener(ACTIVE_WORKOUT_EVENT, refresh);
      window.removeEventListener("storage", refresh);
    };
  }, [userId]);
  const activeWorkoutIsToday = isActiveWorkoutToday(activeWorkout);

  // Descartar es al momento y definitivo (como en el iPhone), no una pregunta antes.
  const discardWorkout = () => {
    if (!activeWorkout) return;
    void discardActiveWorkout(activeWorkout, () => setPreview((current) => ({ ...current, open: false })));
  };

  const [completedMeals, setCompletedMeals] = useState<Set<string>>(new Set());
  const readMealsDone = useCallback(() => {
    setCompletedMeals(new Set(readMealsDoneFor(userId)));
  }, [userId]);
  useEffect(() => {
    readMealsDone();
    // MealsList avisa al marcar/desmarcar una comida: Hoy debe reflejarlo.
    window.addEventListener("autopilot:meals-updated", readMealsDone);
    return () => window.removeEventListener("autopilot:meals-updated", readMealsDone);
  }, [readMealsDone]);

  // La semana (lunes a domingo) y el día elegido en la tira: hoy al entrar. Cambiar de día solo
  // cambia la tarjeta con lo que ya hay en el plan: nunca vuelve a pedir nada a la red.
  const now = new Date();
  const week = weekDays(now);
  const todayIndex = week.findIndex((day) => day.isToday);
  const [selectedKey, setSelectedKey] = useState(() => localDate(now));
  const selected = week.find((day) => day.key === selectedKey) ?? week[todayIndex];
  const previousIndex = useRef(selected.index);
  const [slideFrom, setSlideFrom] = useState<"left" | "right" | null>(null);
  const [announce, setAnnounce] = useState("");
  const trained = new Set(trainedDates);

  // La sesión de hoy es la siguiente de la rutina que falta esta semana, sea el día que sea
  // (nunca «descanso» solo por el día de la semana). Los demás días, la sesión del plan para ese día.
  const sessions = routineSessions(dayPlans);
  const todayPlan = nextPendingSession(sessions, completedDays);
  const weekComplete = sessions.length > 0 && !todayPlan;
  const nextLine = todayPlan
    ? "Ahora toca descansar."
    : weekComplete
      ? sessions.length === 1 ? "Has hecho tu sesión de esta semana." : `Has hecho tus ${sessions.length} sesiones de esta semana.`
      : "";
  const doneDateOf = (day: string) => Object.keys(doneByDate).find((date) => doneByDate[date]?.includes(day));

  const cardFor = (day: WeekDay): DayCard => {
    if (!hasPlan) return { kind: "starter" };
    if (sessions.length === 0) return { kind: "empty" };
    const doneThere = sessions.find((session) => doneByDate[day.key]?.includes(session.day));
    if (day.isToday) {
      if (activeWorkout && activeWorkoutIsToday) {
        const sets = Object.values(activeWorkout.logs).flat().filter((set) => !set.isWarmup);
        return { kind: "session", plan: activeWorkout.plan, status: "resume", detail: `${sets.filter((set) => set.done).length} de ${plural(sets.length, "serie", "series")}` };
      }
      if (completedToday) {
        return doneThere
          ? { kind: "session", plan: doneThere, status: "done", doneOn: day.key, detail: nextLine || undefined }
          : { kind: "trained", line: nextLine || "Buen trabajo. Hoy toca recuperar." };
      }
      if (todayPlan) return { kind: "session", plan: todayPlan, status: "start" };
      return { kind: "rest", title: "Semana completa", line: `${nextLine} El lunes empieza otra vuelta.` };
    }
    if (doneThere) return { kind: "session", plan: doneThere, status: "done", doneOn: day.key };
    if (trained.has(day.key)) return { kind: "trained", line: "Ya cuenta en tu semana." };
    const planned = sessions.find((session) => session.day === day.planKey);
    if (planned) {
      return completedDays.includes(planned.day)
        ? { kind: "session", plan: planned, status: "done", doneOn: doneDateOf(planned.day) }
        : { kind: "session", plan: planned, status: "start" };
    }
    return { kind: "rest", title: "Descanso", line: "Recuperar también forma parte del plan." };
  };
  const card = cardFor(selected);
  const glance = useTrainingGlance(userId, completedToday);

  // La frase es de hoy, elijas el día que elijas.
  const todayCard = cardFor(week.find((day) => day.isToday) ?? selected);
  const moment: HomeMoment = todayCard.kind === "starter" || todayCard.kind === "empty" ? todayCard.kind
      : todayCard.kind === "trained" || (todayCard.kind === "session" && todayCard.status === "done") ? "done"
        : todayCard.kind === "rest" ? "week"
          : todayCard.status === "resume" ? "resume" : "start";
  const greeting = homeGreeting(
    moment,
    now,
    activeWorkout ? Object.values(activeWorkout.logs).flat().filter((set) => !set.isWarmup && !set.done).length : 0,
  );

  // Foto de la sesión: su portada (propia o de IA), la del primer ejercicio en movimiento y,
  // si aún no hay ninguna, la de marca (siempre hay una foto real en una sesión de gimnasio).
  const exerciseMetadata = useExerciseMetadata(dayPlans);
  const metaOf = (exercise: { exercise_id: string; name: string }) => exerciseMetadata.byId[exercise.exercise_id] || exerciseMetadata.byName[exercise.name];
  // En ancho, el título principal ya lo pone la barra de arriba.
  const Title = useIsMobile() ? "h1" : "h2";
  // Hoy: cuenta hasta la primera foto (solo en modo de medida) y precarga la sesión de hoy por
  // detrás: sus miniaturas, la foto grande del primer ejercicio (la que abre el entreno) y su clip.
  // Igual que `prefetchToday` en la app (`MediaPrefetch.today`).
  useEffect(() => { beginFirstImage("hoy"); }, []);
  const todayExercises = todayPlan?.type === "gimnasio" ? todayPlan.exercises ?? [] : [];
  const todayMediaKey = JSON.stringify(todayExercises.map((exercise) => {
    const metadata = metaOf(exercise);
    return [metadata?.image_url || exercise.image_url || null, metadata?.video_url || exercise.video_url || null];
  }));
  useEffect(() => {
    const items = (JSON.parse(todayMediaKey) as [string | null, string | null][]).map(([image, video]) => ({ image, video }));
    if (items.length > 0) prefetchMedia(todayMedia(items));
  }, [todayMediaKey]);

  // Objetivo de kcal del día y comidas marcadas hoy.
  const macroError = macros ? nutritionMacroError(macros) : null;
  const calorieTarget = macros && !macroError
    ? dayKcal(macros.calories, macros.protein, macros.carbs, macros.fats)
    : null;
  const doneMealCount = meals.filter((meal) => completedMeals.has(meal.name)).length;

  // Hoja de la sesión: sus ejercicios y su acción (o lo registrado, si ya está hecha).
  const [preview, setPreview] = useState<{ open: boolean; plan: DayPlan | null; done: boolean; day: WeekDay }>(() => ({ open: false, plan: null, done: false, day: selected }));
  const previewPlan = preview.plan;
  const previewResumable = Boolean(activeWorkout && previewPlan && previewPlan.day === activeWorkout.plan.day && !preview.done);
  const previewExercises = previewPlan?.exercises ?? [];
  const previewSets = previewExercises.reduce((total, exercise) => total + (Number(exercise.series) || 0), 0);
  const previewSummary = previewPlan?.type === "gimnasio"
    ? [previewExercises.length && plural(previewExercises.length, "ejercicio", "ejercicios"), previewSets && plural(previewSets, "serie", "series")].filter(Boolean).join(" · ")
    : [previewPlan?.intensity, previewPlan?.duration].filter(Boolean).join(" · ");
  const previewTitle = preview.done
    ? `Completado ${dayPhrase(preview.day, todayIndex)}`
    : `${previewPlan?.type === "actividad" ? "Actividad" : "Sesión"} ${ofDay(preview.day, todayIndex)}`;
  const previewDescription = previewPlan
    ? `${planTitle(previewPlan)}${previewSummary ? ` · ${previewSummary}` : ""}`
    : "Tu sesión de hoy ya está registrada.";

  const openPreview = (plan: DayPlan | null, done = false) => {
    void hapticTap();
    setPreview({ open: true, plan, done, day: selected });
  };

  const startPreviewSession = () => {
    if (!previewPlan) return;
    void hapticTap();
    setPreview((current) => ({ ...current, open: false }));
    if (previewResumable && onResumeWorkout) onResumeWorkout();
    else onStartWorkout?.(previewPlan.day);
  };

  const completePreviewActivity = async () => {
    if (!previewPlan || !onCompleteActivity) return;
    if (!await onCompleteActivity(previewPlan.day)) return;
    setPreview((current) => ({ ...current, open: false }));
  };

  /** La acción dorada de la tarjeta: empezar (o continuar) a un toque; una actividad abre su hoja. */
  const runCardAction = () => {
    if (card.kind !== "session") return;
    void hapticTap();
    if (card.status === "resume" && onResumeWorkout) onResumeWorkout();
    else if (card.plan.type !== "gimnasio") openPreview(card.plan);
    else onStartWorkout?.(card.plan.day);
  };

  const cardSummary = (value: DayCard) => {
    switch (value.kind) {
      case "starter": return "Prepara tu rutina inicial gratis";
      case "empty": return "Sin sesiones";
      case "rest": return value.title;
      case "trained": return "Hoy ya has entrenado";
      case "session": return `${planName(value.plan)}${value.status === "done" ? ", hecha" : ""}`;
    }
  };

  const selectDay = (day: WeekDay) => {
    if (day.key === selected.key) return;
    void hapticSelection();
    setSlideFrom(day.index > previousIndex.current ? "right" : "left");
    previousIndex.current = day.index;
    setSelectedKey(day.key);
    setAnnounce(`${dayTitle(day, todayIndex)}: ${cardSummary(cardFor(day))}`);
  };

  // Deslizar la tarjeta: sigue al dedo y pasa de día, como en la app. Al arrastrar no se pulsa nada.
  const drag = useRef({ x: 0, y: 0, dx: 0, moved: false });
  const dragHandlers = {
    onTouchStart: (e: TouchEvent<HTMLDivElement>) => { drag.current = { x: e.touches[0].clientX, y: e.touches[0].clientY, dx: 0, moved: false }; },
    onTouchMove: (e: TouchEvent<HTMLDivElement>) => {
      const d = drag.current, dx = e.touches[0].clientX - d.x, dy = e.touches[0].clientY - d.y;
      if (!d.moved && (Math.abs(dx) < 10 || Math.abs(dx) < Math.abs(dy))) return;
      d.moved = true;
      // En los extremos de la semana cede menos: no hay más días.
      d.dx = week[selected.index + (dx < 0 ? 1 : -1)] ? dx : dx / 4;
      e.currentTarget.style.transition = "none";
      e.currentTarget.style.transform = `translateX(${d.dx}px)`;
    },
    onTouchEnd: (e: TouchEvent<HTMLDivElement>) => {
      const { dx, moved } = drag.current;
      if (!moved) return;
      const next = week[selected.index + (dx < 0 ? 1 : -1)];
      if (next && Math.abs(dx) > 60) { selectDay(next); return; }
      e.currentTarget.style.transition = "transform 0.3s cubic-bezier(0.32, 0.72, 0, 1)";
      e.currentTarget.style.transform = "";
    },
    onTouchCancel: (e: TouchEvent<HTMLDivElement>) => { e.currentTarget.style.transform = ""; },
    onClickCapture: (e: MouseEvent<HTMLDivElement>) => { if (drag.current.moved) { e.preventDefault(); e.stopPropagation(); drag.current.moved = false; } },
  };

  return (
    // La misma columna en el móvil y, más grande y centrada, en la web ancha (como el iPhone).
    // Escritorio (rediseño 12-2026): todo el ancho; la tarjeta del día a la izquierda y, en columna
    // a la derecha, la semana, las comidas y el físico.
    <div className="mx-auto flex w-full max-w-[680px] flex-col gap-4 pb-2 lg:grid lg:max-w-none lg:grid-cols-[minmax(0,1.7fr)_minmax(0,1fr)] lg:gap-x-8 lg:gap-y-5">
      {/* Cabecera de Hoy, igual que en iPhone: una frase según cómo va el día. */}
      <header className="relative -mt-3 lg:col-span-2 lg:mt-0">
        <Title data-nav-title className="sr-only">Hoy</Title>
        <GreetingHeader greeting={greeting} />
      </header>

      {/* La semana con el dibujo del calendario de la racha: una raya amarilla en lo entrenado y el día elegido con el tinte de «aquí estás» (`weekStrip` en la app). */}
      <div role="group" aria-label="Esta semana" className="flex lg:col-span-2 lg:max-w-[560px]">
        {week.map((day) => {
          const isSelected = day.key === selected.key;
          const done = trained.has(day.key);
          return (
            <button
              type="button"
              onClick={() => selectDay(day)}
              aria-pressed={isSelected}
              aria-label={`${day.name} ${day.day}${day.isToday ? ", hoy" : ""}${done ? ", entrenaste" : ""}`}
              key={day.key}
              className="flex min-w-0 flex-1 justify-center transition-transform duration-150 active:scale-95 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
            >
              <span className={cn("flex w-full max-w-[60px] flex-col items-center gap-1 rounded-[12px] py-1.5", isSelected && "here")}>
                <span className={cn("type-footnote", !isSelected && "text-muted-foreground")}>{day.letter}</span>
                <span className={cn("flex h-6 items-center justify-center type-callout tabular-nums",
                  done || day.isToday || isSelected ? "font-semibold" : "text-muted-foreground")}>{day.day}</span>
                <span aria-hidden="true" className={cn("h-[3px] w-[18px] rounded-full", done ? "bg-primary" : day.isToday && !isSelected ? "bg-foreground" : "bg-transparent")} />
              </span>
            </button>
          );
        })}
      </div>

      {/* La tarjeta del día elegido: su sesión del plan, el descanso o lo hecho */}
      <section aria-labelledby="hoy-dia" className="-mx-4 overflow-x-clip px-4 lg:mx-0 lg:px-0">
        {/* El día va dentro de la tarjeta (como la app nativa); aquí solo para lectores de pantalla. */}
        <h2 id="hoy-dia" className="sr-only">{dayTitle(selected, todayIndex)}</h2>
        <p className="sr-only" aria-live="polite">{announce}</p>
        <div
          key={selected.key}
          {...dragHandlers}
          className={cn(
            "touch-pan-y",
            slideFrom && "animate-in duration-300 ease-out motion-reduce:animate-none",
            slideFrom === "right" && "slide-in-from-right-full",
            slideFrom === "left" && "slide-in-from-left-full",
          )}
        >
          {card.kind === "starter" ? (
            // Sin rutina todavía (también si la inicial quedó pendiente): la invitación con su botón, nunca un aviso
            // de espera. Es la misma tarjeta que Entrenar y que `StarterRoutineCard` en la app.
            <div className="flex min-h-[196px] flex-col justify-center rounded-sheet bg-card p-4 sm:min-h-[248px]">
              <EmptyState
                icon={Dumbbell}
                title="Prepara tu rutina inicial gratis"
                description="Te la preparamos en unos segundos."
                className="py-6"
              />
              <Button size="lg" className="w-full" disabled={preparingRoutine} onClick={onPrepareRoutine}>
                {preparingRoutine ? "Preparando…" : "Preparar mi rutina gratis"}
              </Button>
            </div>
          ) : card.kind === "session" ? (
            <SessionCard
              plan={card.plan}
              status={card.status}
              detail={card.detail}
              glance={glance}
              next={selected.isToday && card.status === "done" ? todayPlan ?? undefined : undefined}
              onAction={runCardAction}
              onDiscard={card.status === "resume" ? () => { void hapticTap(); discardWorkout(); } : undefined}
            />
          ) : (
            <CalmCard
              next={card.kind === "trained" && selected.isToday ? todayPlan ?? undefined : undefined}
              title={card.kind === "empty" ? "Sin sesiones" : card.kind === "trained" ? "Hoy ya has entrenado" : card.title}
              figure={card.kind === "empty" ? "Press banca" : card.kind === "trained" ? "Movilidad torácica" : card.title === "Descanso" ? "Paseo suave" : "Respiración 90 90"}
              line={card.kind === "empty" ? "Edita tu rutina para añadir tus sesiones." : card.line}
              done={card.kind === "trained"}
              action={card.kind === "empty" && onEditRoutine ? (
                <button type="button" onClick={() => { void hapticTap(); onEditRoutine(); }}
                  className="btn-gold flex h-12 flex-1 items-center justify-center gap-2 rounded-full bg-primary type-headline text-primary-foreground transition-transform duration-150 active:scale-[0.98] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
                  Editar plan
                </button>
              ) : undefined}
            />
          )}
        </div>
      </section>

      <HomeExtras
        userId={userId}
        sessions={sessions}
        completedDays={completedDays}
        weekKg={glance?.weekKg ?? null}
        weekSets={glance?.weekSets ?? null}
        calorieTarget={calorieTarget}
        mealCount={meals.length}
        mealsDone={doneMealCount}
        onNutrition={() => onNavigate("nutrition")}
        onScan={() => onOpenScan ? onOpenScan() : onNavigate("progress")}
        plus={onUpgrade && moment !== "starter" && moment !== "resume" ? { ...plusStep(moment), onUpgrade } : null}
        onWeek={() => onOpenPlan ? onOpenPlan() : onNavigate("training")}
      />

      <ResponsiveSheet
        open={preview.open}
        onOpenChange={(open) => setPreview((current) => ({ ...current, open }))}
        title={previewTitle}
        description={previewDescription}
        footer={
          preview.done ? (
            <Button size="lg" className="w-full" onClick={() => { void hapticTap(); setPreview((current) => ({ ...current, open: false })); onNavigate("progress"); }}>
              Ver mi progreso
            </Button>
          ) : previewPlan ? (
            previewPlan.type === "actividad" ? (
              <Button size="lg" className="w-full" onClick={() => void completePreviewActivity()}>
                Marcar actividad como hecha
              </Button>
            ) : (
              <div className="flex flex-col gap-1">
                <Button size="lg" className="w-full" onClick={startPreviewSession}>
                  <Play className="h-[18px] w-[18px]" fill="currentColor" strokeWidth={0} aria-hidden="true" />
                  {previewResumable ? "Continuar entreno" : "Empezar entrenamiento"}
                </Button>
                {previewResumable && (
                  <Button type="button" variant="plain" size="sm" className="w-full" onClick={() => { void hapticTap(); discardWorkout(); }}>
                    Descartar sesión
                  </Button>
                )}
              </div>
            )
          ) : null
        }
      >
        {preview.done ? null : previewPlan?.type === "gimnasio" ? (
          previewExercises.length ? (
            <ListGroup aria-label="Ejercicios de la sesión">
              {previewExercises.map((exercise, index) => {
                const metadata = metaOf(exercise);
                const image = metadata?.image_url || exercise.image_url;
                const video = metadata?.video_url || exercise.video_url;
                const info = [exercise.rest, exercise.muscle_group || metadata?.muscle_group].filter(Boolean).join(" · ");
                return (
                  <ListRow
                    key={`${previewPlan.day}-${exercise.exercise_id || exercise.name}-${index}`}
                    leading={<ExerciseThumb image={image} video={video} name={exercise.name} pattern={metadata?.movement_pattern} muscleGroup={exercise.muscle_group || metadata?.muscle_group} size="md" />}
                    title={exercise.name}
                    subtitle={info || undefined}
                    value={`${exercise.series} × ${exercise.reps}`}
                  />
                );
              })}
            </ListGroup>
          ) : (
            <p className="py-4 type-subhead text-muted-foreground">Añade ejercicios a esta sesión desde Entrenar.</p>
          )
        ) : previewPlan ? (
          <ListGroup aria-label="Detalle de la actividad">
            <ListRow icon={<Flame />} title="Intensidad" value={previewPlan.intensity || "Libre"} />
            <ListRow icon={<Clock />} title="Duración" value={previewPlan.duration || "Libre"} />
          </ListGroup>
        ) : null}
      </ResponsiveSheet>
    </div>
  );
};

const sessionLineOf = (plan: DayPlan) => {
  const count = plan.exercises?.length ?? 0, minutes = plan.type === "gimnasio" ? estimateMinutes(plan) : null;
  return plan.type === "gimnasio"
    ? [minutes && `${minutes}\u00a0min`, count && plural(count, "ejercicio", "ejercicios")].filter(Boolean).join(" · ")
    : [plan.intensity, plan.duration].filter(Boolean).join(" · ");
};
/** «ayer», «hace 5 días». */
const agoText = (day: string) => {
  const [y, m, d] = day.split("-").map(Number), today = new Date();
  const days = Math.round((new Date(today.getFullYear(), today.getMonth(), today.getDate()).getTime() - new Date(y, m - 1, d).getTime()) / 864e5);
  return days <= 0 ? "hoy" : days === 1 ? "ayer" : `hace ${days} días`;
};
const namesOf = (plan: DayPlan) => (plan.exercises ?? []).map((exercise) => exercise.name);

/**
 * La portada del día (como `sessionCard` en la app). Solo informa: el entreno empieza únicamente con su botón, nunca al
 * deslizar o rozar la tarjeta. Hecha, enseña lo de hoy y, debajo, lo próximo.
 */
const SessionCard = ({ plan, status, detail, next, glance, onAction, onDiscard }: {
  glance: TrainingGlance | null;
  plan: DayPlan;
  status: "start" | "resume" | "done";
  detail?: string;
  next?: DayPlan;
  onAction: () => void;
  onDiscard?: () => void;
}) => {
  const gym = plan.type === "gimnasio", name = planName(plan), done = status === "done";
  const last = glance && !done ? lastSession(glance, namesOf(plan)) : null;
  const rows = gym && !done ? (plan.exercises ?? []).slice(0, 5).map((exercise) => ({
    name: exercise.name, sets: `${exercise.series} × ${exercise.reps}`, load: glance?.lastKg[exercise.name],
  })) : [];
  const extra = gym && !done ? (plan.exercises?.length ?? 0) - rows.length : 0;
  if (extra > 0) rows.push({ name: `${plural(extra, "ejercicio", "ejercicios")} más`, sets: "", load: undefined });
  return (
    <div role="group" aria-label={`${planTitle(plan)}${done ? ", hecha" : ""}`} className="space-y-3">
      <SessionCover name={name} line={done ? "Completado" : detail ?? sessionLineOf(plan)} exercises={namesOf(plan)} done={done} rows={rows}
        note={last ? { label: `Última vez, ${agoText(last.day)}`, value: `${groupedInt(last.kg)} kg` } : undefined}>
        {!done && (
          <div className="flex items-center gap-2">
            <Button size="lg" className="flex-1" onClick={onAction} aria-label={`${status === "resume" ? "Continuar" : gym ? "Empezar" : "Ver la actividad"} ${name}`}>
              {status === "resume" ? "Continuar" : gym ? "Empezar" : "Ver actividad"}
            </Button>
            {onDiscard && <Button size="lg" variant="secondary" className="flex-1" onClick={onDiscard}>Descartar</Button>}
          </div>
        )}
      </SessionCover>
      {next && <NextUp plan={next} />}
    </div>
  );
};

/** Lo próximo, cuando lo de hoy ya está: su figura, su nombre y lo que dura (`NextUp` en la app). */
const NextUp = ({ plan }: { plan: DayPlan }) => (
  <FigureRow caption="Próximo entreno" title={planName(plan)} trailing={sessionLineOf(plan).split(" · ")[0]} exercises={namesOf(plan)} />
);

/** Descanso, semana completa o entreno hecho: la misma portada, con una figura de recuperación (`calmCard` en la app). */
const CalmCard = ({ title, line, figure, done = false, action, next }: { title: string; line: string; figure: string; done?: boolean; action?: ReactNode; next?: DayPlan }) => (
  <div className="space-y-3">
    <SessionCover name={title} line={line} exercises={[figure]} done={done}>{!done && action ? <div className="flex">{action}</div> : null}</SessionCover>
    {next && <NextUp plan={next} />}
  </div>
);

type HomeScan = { taken_at: string; physique: number | null };

/**
 * Debajo de la sesión, lo que completa el día en tarjetas a todo el ancho, las mismas que Progreso: la semana,
 * las comidas y el físico (`HomeDashboardExtras` en la app). Los récords viven solo en Progreso.
 */
const HomeExtras = ({ userId, sessions, completedDays, weekKg, weekSets, calorieTarget, mealCount, mealsDone, onNutrition, onScan, onWeek, plus }: {
  /** Lo que Plus haría justo ahora; una sola fila, sin repetirse en otra parte de Hoy. */
  plus: { title: string; detail: string; onUpgrade: () => void | Promise<void> } | null;
  userId?: string;
  sessions: DayPlan[];
  completedDays: string[];
  weekKg: number | null;
  weekSets: number | null;
  calorieTarget: number | null;
  mealCount: number;
  mealsDone: number;
  onNutrition: () => void;
  onScan: () => void;
  onWeek: () => void;
}) => {
  const [latestScan, setLatestScan] = useState<HomeScan | null>(null);
  const [scanLoaded, setScanLoaded] = useState(false);
  const [scanFailed, setScanFailed] = useState(false);
  const [plusOpen, setPlusOpen] = useState(false);

  useEffect(() => {
    let active = true;
    if (!userId) { setLatestScan(null); setScanLoaded(true); return; }
    void supabase.from("scan_history").select("taken_at,physique")
      .eq("user_id", userId).order("taken_at", { ascending: false }).limit(1)
      .then((result) => {
        if (!active) return;
        setLatestScan(result.error ? null : ((result.data?.[0] as HomeScan | undefined) ?? null));
        setScanFailed(Boolean(result.error));
        setScanLoaded(true);
      });
    return () => { active = false; };
  }, [userId]);

  const scanDate = latestScan?.taken_at ? new Date(latestScan.taken_at.length === 10 ? `${latestScan.taken_at}T00:00:00` : latestScan.taken_at) : null;
  const scanAge = scanDate && !Number.isNaN(scanDate.getTime())
    ? Math.max(0, Math.floor((new Date(new Date().toDateString()).getTime() - new Date(scanDate.toDateString()).getTime()) / 86400000))
    : null;
  const scanLabel = scanAge === null ? undefined : scanAge === 0 ? "Hoy" : scanAge === 1 ? "Ayer" : `Hace ${scanAge} días`;
  const physique = latestScan?.physique ?? null;
  const doneCount = sessions.filter((session) => completedDays.includes(session.day)).length;

  return (
    <div className="grid gap-3.5 lg:content-start">
      {sessions.length > 0 && (
        // Tres cifras de la semana en una sola tarjeta (`weekPanel` en la app).
        <button type="button" onClick={() => { void hapticTap(); onWeek(); }} aria-label={`Esta semana: ${doneCount} de ${sessions.length} sesiones${weekKg ? `, ${groupedInt(weekKg)} kg` : ""}${weekSets === null ? "" : `, ${weekSets} series`}`}
          className="surface-card grid w-full auto-cols-fr grid-flow-col gap-3 px-[18px] py-4 text-left transition-opacity duration-150 active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
          {/* Sin kilos anotados (peso corporal), la cifra no aporta: no se enseña «0». */}
          {weekKg !== 0 && <WeekFigure value={weekKg === null ? "–" : groupedInt(weekKg)} label="kg esta semana" />}
          <WeekFigure value={`${doneCount} de ${sessions.length}`} label="sesiones" />
          <WeekFigure value={weekSets === null ? "–" : String(weekSets)} label="series" />
        </button>
      )}
      {plus && (
        <button type="button" onClick={() => { void hapticTap(); setPlusOpen(true); }}
          className="surface-card flex w-full items-center gap-3 p-4 text-left transition-opacity duration-150 active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
          <span aria-hidden="true" className="flex h-[26px] w-[26px] shrink-0 items-center justify-center text-primary"><Sparkles className="h-[21px] w-[21px]" strokeWidth={1.75} /></span>
          <span className="min-w-0 flex-1"><span className="block type-headline">{plus.title}</span><span className="mt-0.5 block type-subhead text-muted-foreground">{plus.detail}</span></span>
          <ChevronRight className="h-4 w-4 shrink-0 text-muted-foreground/70" strokeWidth={2.5} aria-hidden="true" />
        </button>
      )}
      {plus && <PlusSheet open={plusOpen} onOpenChange={setPlusOpen} onUpgrade={plus.onUpgrade} />}
      {/* Las calorías del día en una línea; con comidas del plan, un tramo por comida debajo. */}
      <ProgressPanel title={mealCount > 0 ? "Comidas" : "Calorías"} icon={Utensils} detail={calorieTarget ? `${groupedInt(calorieTarget)} kcal` : "Diario y objetivos"} strong={Boolean(calorieTarget)} onClick={onNutrition}>
        {mealCount > 0 ? (
          <span role="img" aria-label={`${mealsDone} de ${mealCount} hechas`} className="flex gap-1.5">
            {Array.from({ length: mealCount }, (_, i) => <span key={i} className={cn("h-1 flex-1 rounded-full", i < mealsDone ? "bg-primary" : "bg-secondary")} />)}
          </span>
        ) : null}
      </ProgressPanel>
      <ProgressPanel title="Físico" icon={Camera} detail={scanFailed ? "Sin conexión" : scanLabel} onClick={onScan}>
        {physique != null ? (
          <span className="flex items-center justify-between gap-4">
            <PanelFigure value={physique.toLocaleString("es-ES", { maximumFractionDigits: 1, minimumFractionDigits: 1 })} unit="de 10" />
            <svg aria-hidden="true" viewBox="0 0 64 64" className="h-[54px] w-[54px] shrink-0 -rotate-90">
              <circle cx="32" cy="32" r="28.5" fill="none" strokeWidth="7" className="stroke-secondary" />
              <circle cx="32" cy="32" r="28.5" fill="none" strokeWidth="7" strokeLinecap="round" pathLength={1} strokeDasharray={`${Math.min(1, Math.max(0, physique / 10))} 1`} className="stroke-primary" />
            </svg>
          </span>
        ) : <span className="type-subhead text-muted-foreground">{scanLoaded ? "Sin escáner todavía" : "Cargando…"}</span>}
      </ProgressPanel>
    </div>
  );
};

/** Cifra de la semana con su nombre debajo. */
const WeekFigure = ({ value, label }: { value: string; label: string }) => (
  <span className="min-w-0"><span className="block truncate type-title2 tabular-nums">{value}</span><span className="mt-0.5 block type-caption1 text-muted-foreground">{label}</span></span>
);

/** Cifra grande con su unidad (`ProgressFigure` en la app). */
const PanelFigure = ({ value, unit }: { value: string; unit: string }) => (
  <span className="flex items-baseline gap-1.5"><span className="type-figure text-[34px] leading-none tabular-nums">{value}</span><span className="type-title3 text-muted-foreground">{unit}</span></span>
);

export default HomeOverview;
