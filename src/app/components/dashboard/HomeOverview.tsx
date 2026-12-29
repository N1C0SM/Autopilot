import { dayKcal } from "@/shared/lib/dayKcal";
import { readMealsDone as readMealsDoneFor } from "@/shared/lib/mealsDone";
import { useCallback, useEffect, useRef, useState, type ReactNode } from "react";
import { CalendarDays, Camera, Check, ChevronRight, Clock, Dumbbell, Flame, Play, Sparkles, Utensils } from "lucide-react";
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
import { useSessionCover } from "@/shared/hooks/useSessionCover";
import { useExerciseMetadata } from "@/shared/hooks/useExerciseMetadata";
import homeGymPhoto from "@/shared/assets/landing/home-gym-hero.png";
import { BRAND_PHOTOS, useBrandPhotos } from "@/shared/lib/brandPhotos";
import { nextPendingSession, routineSessions, ROUTINE_KEYS } from "@/shared/lib/routineOrder";
import { ProgressPanel } from "@/app/components/progress/ProgressPanel";
import ResponsiveSheet from "@/app/components/dashboard/ResponsiveSheet";
import GreetingHeader from "@/app/components/dashboard/GreetingHeader";
import PlusSheet from "@/app/components/dashboard/PlusSheet";
import { callName, homeGreeting, plusStep, type HomeMoment } from "@/shared/lib/greetings";
import { ExerciseThumb } from "@/app/components/ExerciseMedia";
import ExerciseLoop, { prefetchMedia } from "@/app/components/ExerciseLoop";
import { todayMedia } from "@/shared/lib/mediaPrefetch";
import { fastImage, HERO_SIDE } from "@/shared/lib/fastImage";
import { beginFirstImage, noteImageShown } from "@/shared/lib/mediaTiming";
import { ListGroup, ListRow } from "@/shared/components/ui/list";
// Músculos y duración de la sesión: la misma regla que Entrenar (`sessionSummary.ts`).
import { countLabel as plural, estimateMinutes, sessionMuscles } from "@/shared/lib/sessionSummary";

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
  useBrandPhotos(); // repinta las fotos de marca cuando llega su URL actual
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
    ? `Siguiente: ${planName(todayPlan)}.`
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
  const cardPlan = card.kind === "session" ? card.plan : null;

  // La frase es de hoy, elijas el día que elijas.
  const todayCard = cardFor(week.find((day) => day.isToday) ?? selected);
  const moment: HomeMoment = todayCard.kind === "starter" || todayCard.kind === "empty" ? todayCard.kind
      : todayCard.kind === "trained" || (todayCard.kind === "session" && todayCard.status === "done") ? "done"
        : todayCard.kind === "rest" ? "week"
          : todayCard.status === "resume" ? "resume" : "start";
  const greeting = homeGreeting(
    moment,
    callName(profileName),
    todayCard.kind === "session" && todayCard.plan.type === "gimnasio" ? estimateMinutes(todayCard.plan) : null,
    activeWorkout ? Object.values(activeWorkout.logs).flat().filter((set) => !set.isWarmup && !set.done).length : 0,
  );

  // Foto de la sesión: su portada (propia o de IA), la del primer ejercicio en movimiento y,
  // si aún no hay ninguna, la de marca (siempre hay una foto real en una sesión de gimnasio).
  const exerciseMetadata = useExerciseMetadata(dayPlans);
  const metaOf = (exercise: { exercise_id: string; name: string }) => exerciseMetadata.byId[exercise.exercise_id] || exerciseMetadata.byName[exercise.name];
  // En ancho, el título principal ya lo pone la barra de arriba.
  const Title = useIsMobile() ? "h1" : "h2";
  const isGymCard = cardPlan?.type === "gimnasio";
  const coverExercises = isGymCard ? cardPlan.exercises ?? [] : [];
  const firstExercise = coverExercises[0];
  // Siempre a tamaño de portada (1000 px), la misma que abre el entreno: la del plan puede ser la original de ~2 MB.
  const firstExerciseImage = firstExercise
    ? fastImage(metaOf(firstExercise)?.image_url || firstExercise.image_url || null, HERO_SIDE) ?? null
    : null;
  const aiCover = useSessionCover(coverExercises.map((exercise) => exercise.exercise_id), firstExerciseImage);
  const ownCover = cardPlan?.cover_url ? fastImage(cardPlan.cover_url, HERO_SIDE) ?? null : null;
  // Rediseño 12-2026: la foto de marca del atleta (como la app nativa), salvo portada propia.
  const cardPhoto = isGymCard ? ownCover || homeGymPhoto : null;
  void aiCover;
  // Sin portada propia, la sesión se mueve con el clip de su primer ejercicio (como `routineThumb`).
  const cardVideo: string | null = null;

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
      case "trained": return "Entreno hecho";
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

  return (
    // La misma columna en el móvil y, más grande y centrada, en la web ancha (como el iPhone).
    // Escritorio (rediseño 12-2026): todo el ancho; la tarjeta del día a la izquierda y, en columna
    // a la derecha, la semana, las comidas y el físico.
    <div className="mx-auto flex w-full max-w-[680px] flex-col gap-4 pb-2 lg:grid lg:max-w-none lg:grid-cols-[minmax(0,1.7fr)_minmax(0,1fr)] lg:gap-x-8 lg:gap-y-5">
      {/* Cabecera de Hoy, igual que en iPhone: una frase según cómo va el día. */}
      <header className="relative lg:col-span-2">
        <Title data-nav-title className="sr-only">Hoy</Title>
        <GreetingHeader greeting={greeting} />
      </header>

      {/* La semana con el dibujo del calendario de la racha: entrenados en círculo dorado, hoy con su aro (`weekStrip` en la app). */}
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
              <span className={cn("flex w-full max-w-[60px] flex-col items-center gap-1.5 rounded-[16px] py-2", isSelected && "bg-card")}>
                <span className={cn("type-footnote", isSelected ? "text-foreground" : "text-muted-foreground")}>{day.letter}</span>
                <span className={cn("flex h-9 w-9 items-center justify-center rounded-full type-subhead tabular-nums",
                  done ? "bg-primary font-semibold text-primary-foreground" : day.isToday && "font-semibold ring-[1.5px] ring-inset ring-primary")}>{day.day}</span>
              </span>
            </button>
          );
        })}
      </div>

      {/* La tarjeta del día elegido: su sesión del plan, el descanso o lo hecho */}
      <section aria-labelledby="hoy-dia">
        {/* El día va dentro de la tarjeta (como la app nativa); aquí solo para lectores de pantalla. */}
        <h2 id="hoy-dia" className="sr-only">{dayTitle(selected, todayIndex)}</h2>
        <p className="sr-only" aria-live="polite">{announce}</p>
        <div
          key={selected.key}
          className={cn(
            slideFrom && "animate-in fade-in-0 duration-300 ease-out motion-reduce:animate-none",
            slideFrom === "right" && "slide-in-from-right-3",
            slideFrom === "left" && "slide-in-from-left-3",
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
              photo={cardPhoto}
              video={cardVideo}
              metaMuscle={(exercise) => metaOf(exercise)?.muscle_group}
              onOpen={() => openPreview(card.plan, card.status === "done")}
              onAction={runCardAction}
              kicker={selected.key === week.find((d) => d.isToday)?.key ? "Sesión de hoy" : dayTitle(selected, todayIndex)}
              onDiscard={card.status === "resume" ? () => { void hapticTap(); discardWorkout(); } : undefined}
            />
          ) : (
            <CalmCard
              title={card.kind === "empty" ? "Sin sesiones" : card.kind === "trained" ? "Entreno hecho" : card.title}
              kicker={card.kind === "empty" ? "Tu plan" : dayTitle(selected, todayIndex)}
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

/**
 * La sesión del día (como `sessionCard` en la app): «Entrenamiento», el nombre grande, sus músculos y
 * «45 min · 6 ejercicios», con la foto (o el ejercicio en movimiento) fundida a la derecha. La tarjeta
 * abre la hoja con los ejercicios; la píldora dorada empieza a un toque. Hecha, la marca «Hecha».
 */
const SessionCard = ({ plan, status, detail, photo, video, metaMuscle, onOpen, onAction, kicker, onDiscard }: {
  plan: DayPlan;
  status: "start" | "resume" | "done";
  detail?: string;
  photo: string | null;
  video: string | null;
  metaMuscle: (exercise: { exercise_id: string; name: string }) => string | null | undefined;
  onOpen: () => void;
  onAction: () => void;
  kicker?: string;
  onDiscard?: () => void;
}) => {
  const gym = plan.type === "gimnasio";
  const title = planTitle(plan);
  const name = planName(plan);
  const muscles = sessionMuscles(plan, metaMuscle);
  const count = plan.exercises?.length ?? 0;
  const minutes = gym ? estimateMinutes(plan) : null;
  const line = detail ?? (gym
    ? [minutes && `${minutes}\u00a0min`, count && plural(count, "ejercicio", "ejercicios")].filter(Boolean).join(" · ")
    : [plan.intensity, plan.duration].filter(Boolean).join(" · "));
  const actionLabel = status === "resume" ? "Continuar" : gym ? "Empezar" : "Ver actividad";
  return (
    // Rediseño 12-2026: la tarjeta de la app nativa. Foto a sangre fundida a negro, antetítulo dorado,
    // el nombre condensado en grande y el botón dorado a todo el ancho (con «Descartar» al continuar).
    <div className="dark relative overflow-hidden rounded-sheet bg-black text-white">
      {photo && (
        <span aria-hidden="true" className="absolute inset-0">
          <img key={photo} src={photo} alt="" decoding="async" onLoad={noteImageShown} className="h-full w-full object-cover object-[60%_25%] [filter:brightness(1.05)_contrast(0.92)_saturate(1.05)]" />
          <ExerciseLoop src={video} poster={photo} />
          <span className="absolute inset-0 bg-[linear-gradient(to_top,rgb(0_0_0/0.92)_0%,rgb(0_0_0/0.55)_35%,transparent_65%)]" />
        </span>
      )}
      <button
        type="button"
        onClick={onOpen}
        aria-label={`Ver la sesión ${title}${status === "done" ? ", hecha" : ""}`}
        className={`relative flex min-h-[236px] w-full flex-col justify-end px-5 pt-6 text-left ${status === "done" ? "pb-6" : "pb-[88px]"} focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring sm:min-h-[320px] lg:min-h-[440px] sm:px-7`}
      >
        {/* Hecha: lo dice el antetítulo («✓ Sesión hecha»), sin marca encima del texto. */}
        {/* Sin dorado: en Hoy el dorado es solo el día elegido y el botón (12-2026). */}
        <span className="flex items-center gap-2 type-kicker text-white/80">
          {status === "done" && <DoneTick />}
          {status === "done" ? (gym ? "Sesión hecha" : "Actividad hecha") : kicker ?? (gym ? "Entrenamiento" : "Actividad")}
        </span>
        <span className="mt-2 line-clamp-2 break-words pb-1 type-figure text-[28px] leading-[1.05] text-white sm:text-[30px]">{name}</span>
        {/* Una línea de contexto, como en la app: los músculos y, debajo, minutos y ejercicios. */}
        {muscles && <span className="mt-1.5 line-clamp-2 type-subhead text-white/75">{muscles}</span>}
        {line && <span className="mt-0.5 line-clamp-2 type-subhead tabular-nums text-white/75">{line}</span>}
      </button>
      {status === "done" ? null : (
      <div className="absolute inset-x-5 bottom-5 flex items-center gap-2 sm:inset-x-7">
          <button
            type="button"
            onClick={onAction}
            aria-label={`${status === "resume" ? "Continuar" : gym ? "Empezar" : "Ver la actividad"} ${name}`}
            className="btn-gold flex h-12 flex-1 items-center justify-center gap-2 rounded-full bg-primary type-headline text-primary-foreground transition-transform duration-150 active:scale-[0.98] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
          >
            {gym && <Play aria-hidden="true" className="h-4 w-4" fill="currentColor" strokeWidth={0} />}
            {actionLabel}
          </button>
          {onDiscard && (
            <button type="button" onClick={onDiscard} className="flex h-12 items-center type-subhead font-semibold text-white transition-opacity active:opacity-60">
              Descartar
            </button>
          )}
        </div>
      )}
    </div>
  );
};

/**
 * Descanso, semana completa, plan sin sesiones o un entreno hecho fuera del plan (como `calmCard` en la
 * app): título, una línea y, detrás, la foto de marca muy tenue. Misma altura que la sesión: al cambiar de
 * día la pantalla no salta.
 */
const CalmCard = ({ title, line, done = false, action, kicker = "Hoy" }: { title: string; line: string; done?: boolean; action?: ReactNode; kicker?: string }) => (
  // Misma estructura que la tarjeta de la sesión (foto a sangre con el mismo tratamiento y degradado,
  // antetítulo, nombre grande, línea y la acción abajo a todo el ancho); solo cambia el contenido.
  <div className="dark relative overflow-hidden rounded-sheet bg-black text-white">
    <span aria-hidden="true" className="absolute inset-0">
      <img src={homeGymPhoto} alt="" aria-hidden="true" decoding="async" className="h-full w-full object-cover object-[60%_50%] [filter:brightness(1.05)_contrast(0.92)_saturate(1.05)]" />
      <span className="absolute inset-0 bg-[linear-gradient(to_top,rgb(0_0_0/0.92)_0%,rgb(0_0_0/0.55)_35%,transparent_65%)]" />
    </span>
    <div className={`relative flex min-h-[236px] w-full flex-col justify-end px-5 pt-6 ${action && !done ? "pb-[88px]" : "pb-6"} sm:min-h-[320px] lg:min-h-[440px] sm:px-7`}>
      <span className="flex items-center gap-2 type-kicker text-white/80">{done && <DoneTick />}{done ? "Hecho" : kicker}</span>
      <h3 className="mt-2 line-clamp-2 break-words pb-1 type-figure text-[28px] leading-[1.05] text-white sm:text-[30px]">{title}</h3>
      <p className={`mt-1 line-clamp-2 type-subhead text-white/75`}>{line}</p>
    </div>
    {action && !done && <div className="absolute inset-x-5 bottom-5 flex items-center gap-4 sm:inset-x-7">{action}</div>}
  </div>
);

/** El check cuadrado dorado de la app, a tamaño de antetítulo. */
const DoneTick = () => (
  <span aria-hidden="true" className="flex h-[16px] w-[16px] items-center justify-center rounded-full bg-white/85">
    <Check className="h-2.5 w-2.5 text-black" strokeWidth={3.5} />
  </span>
);

type HomeScan = { taken_at: string; physique: number | null };

/**
 * Debajo de la sesión, lo que completa el día en tarjetas a todo el ancho, las mismas que Progreso: la semana,
 * las comidas y el físico (`HomeDashboardExtras` en la app). Los récords viven solo en Progreso.
 */
const HomeExtras = ({ userId, sessions, completedDays, calorieTarget, mealCount, mealsDone, onNutrition, onScan, onWeek, plus }: {
  /** Lo que Plus haría justo ahora; una sola fila, sin repetirse en otra parte de Hoy. */
  plus: { title: string; detail: string; onUpgrade: () => void | Promise<void> } | null;
  userId?: string;
  sessions: DayPlan[];
  completedDays: string[];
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
        <ProgressPanel title="Tu semana" icon={CalendarDays} detail={`${doneCount} de ${sessions.length}`} onClick={onWeek}>
          <span aria-hidden="true" className="flex gap-1.5">
            {sessions.map((session, i) => <span key={`${session.day}-${i}`} className={cn("h-1.5 flex-1 rounded-full", i < doneCount ? "bg-primary" : "bg-secondary")} />)}
          </span>
        </ProgressPanel>
      )}
      {plus && (
        <button type="button" onClick={() => { void hapticTap(); setPlusOpen(true); }}
          className="surface-card flex w-full items-center gap-3 p-4 text-left transition-opacity duration-150 active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
          <span aria-hidden="true" className="flex h-11 w-11 shrink-0 items-center justify-center rounded-full bg-[hsl(var(--brand-gold,47_100%_74%))] text-black"><Sparkles className="h-5 w-5" strokeWidth={2} /></span>
          <span className="min-w-0 flex-1"><span className="block type-headline">{plus.title}</span><span className="mt-0.5 block type-subhead text-muted-foreground">{plus.detail}</span></span>
          <ChevronRight className="h-4 w-4 shrink-0 text-muted-foreground/70" strokeWidth={2.5} aria-hidden="true" />
        </button>
      )}
      {plus && <PlusSheet open={plusOpen} onOpenChange={setPlusOpen} onUpgrade={plus.onUpgrade} />}
      <ProgressPanel title="Comidas" icon={Utensils} detail={mealCount > 0 ? `${mealsDone} de ${mealCount}` : undefined} onClick={onNutrition}>
        {calorieTarget
          ? <PanelFigure value={groupedInt(calorieTarget)} unit="kcal al día" />
          : <span className="type-subhead text-muted-foreground">Diario y objetivos</span>}
        {mealCount > 0 && (
          <span aria-hidden="true" className="mt-4 flex gap-1.5">
            {Array.from({ length: mealCount }, (_, i) => <span key={i} className={cn("h-2 flex-1 rounded-full", i < mealsDone ? "bg-primary" : "bg-secondary")} />)}
          </span>
        )}
      </ProgressPanel>
      <ProgressPanel title="Tu físico" icon={Camera} detail={scanFailed ? "Sin conexión" : scanLabel} onClick={onScan}>
        {physique != null ? (
          <span className="flex items-center justify-between gap-4">
            <PanelFigure value={physique.toLocaleString("es-ES", { maximumFractionDigits: 1, minimumFractionDigits: 1 })} unit="de 10" />
            <svg aria-hidden="true" viewBox="0 0 64 64" className="h-[54px] w-[54px] shrink-0 -rotate-90">
              <circle cx="32" cy="32" r="28.5" fill="none" strokeWidth="7" className="stroke-secondary" />
              <circle cx="32" cy="32" r="28.5" fill="none" strokeWidth="7" strokeLinecap="round" pathLength={1} strokeDasharray={`${Math.min(1, Math.max(0, physique / 10))} 1`} className="stroke-primary" />
            </svg>
          </span>
        ) : <span className="type-subhead text-muted-foreground">{scanLoaded ? "Hazte una foto y sabrás qué mejorar." : "Cargando…"}</span>}
      </ProgressPanel>
    </div>
  );
};

/** Cifra grande con su unidad (`ProgressFigure` en la app). */
const PanelFigure = ({ value, unit }: { value: string; unit: string }) => (
  <span className="flex items-baseline gap-1.5"><span className="type-figure text-[34px] leading-none tabular-nums">{value}</span><span className="type-title3 text-muted-foreground">{unit}</span></span>
);

export default HomeOverview;
