import { dayKcal } from "@/shared/lib/dayKcal";
import { readMealsDone as readMealsDoneFor } from "@/shared/lib/mealsDone";
import { useCallback, useEffect, useMemo, useRef, useState, type ReactNode } from "react";
import { Activity, Check, ChevronRight, Clock, Dumbbell, Flame, Play, ScanLine, Trophy, UtensilsCrossed } from "lucide-react";
import { Button } from "@/shared/components/ui/button";
import { EmptyState } from "@/shared/components/ui/empty-state";
import { supabase } from "@/shared/integrations/supabase/client";
import type { DayPlan } from "@/shared/types/training";
import type { UserSection } from "@/app/components/UserSidebar";
import { formatTrainingTitle } from "@/shared/lib/trainingDisplay";
import { hapticSelection, hapticTap } from "@/shared/lib/native";
import { nutritionMacroError } from "@/shared/lib/nutritionValidation";
import { groupedInt, kgText } from "@/shared/lib/workoutSummaryFormat";
import { useExerciseIdentity } from "@/shared/hooks/useExerciseIdentity";
import { currentExerciseName, exerciseGroupKey } from "@/shared/lib/exerciseIdentity";
import { cn } from "@/shared/lib/utils";
import { readActiveWorkout, isActiveWorkoutToday, ACTIVE_WORKOUT_EVENT, type ActiveWorkout } from "@/shared/lib/activeWorkout";
import { discardActiveWorkout } from "@/shared/lib/discardWorkout";
import { toast } from "sonner";
import { useSessionCover } from "@/shared/hooks/useSessionCover";
import { useExerciseMetadata } from "@/shared/hooks/useExerciseMetadata";
import homeGymPhoto from "@/shared/assets/landing/home-gym-hero.png";
import { BRAND_PHOTOS, useBrandPhotos } from "@/shared/lib/brandPhotos";
import { nextPendingSession, routineSessions, ROUTINE_KEYS } from "@/shared/lib/routineOrder";
import ResponsiveSheet from "@/app/components/dashboard/ResponsiveSheet";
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
  /** Accesos directos de Hoy a Récords y al Escáner corporal. */
  onOpenRecords?: () => void;
  onOpenScan?: () => void;
  profileName?: string;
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
  onOpenRecords,
  onOpenScan,
  macros,
  completedThisWeek = 0,
  completedDays = [],
  completedToday = false,
  trainedDates = [],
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
    ? `Siguiente: ${planTitle(todayPlan).split(" · ")[0]}.`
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

  // Foto de la sesión: su portada (propia o de IA), la del primer ejercicio en movimiento y,
  // si aún no hay ninguna, la de marca (siempre hay una foto real en una sesión de gimnasio).
  const exerciseMetadata = useExerciseMetadata(dayPlans);
  const metaOf = (exercise: { exercise_id: string; name: string }) => exerciseMetadata.byId[exercise.exercise_id] || exerciseMetadata.byName[exercise.name];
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

  // Cifras del día: objetivo de kcal y proteína (la barra = comidas marcadas hoy) y sesiones de la semana.
  const macroError = macros ? nutritionMacroError(macros) : null;
  const calorieTarget = macros && !macroError
    ? dayKcal(macros.calories, macros.protein, macros.carbs, macros.fats)
    : null;
  const proteinTarget = macros && !macroError ? Math.round(macros.protein) : null;
  const doneMealCount = meals.filter((meal) => completedMeals.has(meal.name)).length;
  const mealsProgress = meals.length ? doneMealCount / meals.length : null;
  const mealsDetail = meals.length ? `${doneMealCount} de ${plural(meals.length, "comida hecha", "comidas hechas")} hoy` : null;
  const sessionCount = Math.min(completedThisWeek, sessions.length);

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

  const openPlan = () => {
    void hapticTap();
    onOpenPlan?.();
  };

  const cardSummary = (value: DayCard) => {
    switch (value.kind) {
      case "starter": return "Prepara tu rutina inicial gratis";
      case "empty": return "Sin sesiones";
      case "rest": return value.title;
      case "trained": return "Entreno hecho";
      case "session": return `${planTitle(value.plan).split(" · ")[0]}${value.status === "done" ? ", hecha" : ""}`;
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
    // Escritorio (rediseño 12-2026): todo el ancho; la tarjeta del día a la izquierda y las cifras
    // del día en columna a la derecha.
    <div className="mx-auto flex w-full max-w-[680px] flex-col gap-4 pb-2 lg:grid lg:max-w-none lg:grid-cols-[minmax(0,1.7fr)_minmax(0,1fr)] lg:gap-x-8 lg:gap-y-5">
      {/* Cabecera de Hoy, igual que en iPhone: marca discreta y título de pantalla. */}
      <header className="lg:col-span-2">
        <p className="type-subhead font-semibold text-muted-foreground">Autopilot</p>
        <h2 data-nav-title className="mt-0.5 type-large-title text-foreground">Hoy</h2>
      </header>

      {/* La tarjeta del día elegido: su sesión del plan, el descanso o lo hecho */}
      <section aria-labelledby="hoy-dia">
        {/* El día va dentro de la tarjeta (como la app nativa); aquí solo para lectores de pantalla. */}
        <h3 id="hoy-dia" className="sr-only">{dayTitle(selected, todayIndex)}</h3>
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

      {/* Tu día en tres cifras: objetivo de kcal y de proteína y las sesiones de la semana */}
      <section aria-label="Tu día" className="hidden grid-cols-3 gap-2.5 lg:grid lg:grid-cols-1 lg:self-start">
        <DayFigure
          label="Calorías"
          value={calorieTarget ? groupedInt(calorieTarget) : null}
          unit="kcal al día"
          progress={calorieTarget ? mealsProgress : null}
          detail={mealsDetail}
          onClick={() => onNavigate("nutrition")}
        />
        <DayFigure
          label="Proteína"
          value={proteinTarget ? groupedInt(proteinTarget) : null}
          unit="g al día"
          progress={proteinTarget ? mealsProgress : null}
          detail={mealsDetail}
          onClick={() => onNavigate("nutrition")}
        />
        <DayFigure
          label="Sesiones"
          value={sessions.length ? `${sessionCount}/${sessions.length}` : null}
          unit="esta semana"
          progress={sessions.length ? sessionCount / sessions.length : null}
          spoken={sessions.length ? `${sessionCount} de ${sessions.length} esta semana` : undefined}
          empty="Por planificar"
          onClick={() => onOpenPlan?.()}
        />
      </section>

      <HomeExtras
        userId={userId}
        weekDone={sessionCount}
        weekTotal={sessions.length}
        calorieTarget={calorieTarget}
        mealCount={meals.length}
        mealsDone={doneMealCount}
        onNutrition={() => onNavigate("nutrition")}
        onScan={() => onOpenScan ? onOpenScan() : onNavigate("progress")}
        onRecords={() => onOpenRecords ? onOpenRecords() : onNavigate("progress")}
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
  const name = title.split(" · ")[0];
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
        className={`relative flex min-h-[236px] w-full flex-col justify-end px-5 pt-6 text-left ${status === "done" ? "pb-6" : "pb-[88px]"} focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring sm:min-h-[320px] sm:px-7`}
      >
        {/* Hecha: lo dice el antetítulo («✓ Sesión hecha»), sin marca encima del texto. */}
        {/* Sin dorado: en Hoy el dorado es solo el día elegido y el botón (12-2026). */}
        <span className="flex items-center gap-2 type-kicker text-white/80">
          {status === "done" && <DoneTick />}
          {status === "done" ? (gym ? "Sesión hecha" : "Actividad hecha") : kicker ?? (gym ? "Entrenamiento" : "Actividad")}
        </span>
        <span className="mt-2 line-clamp-2 break-words type-figure text-[28px] leading-[1.05] text-white sm:text-[38px]">{name}</span>
        {muscles && <span className="mt-1 line-clamp-2 type-subhead text-white/75">{muscles}</span>}
        {line && (
          // Los datos de la sesión en chips de cristal sobre la foto (min, ejercicios o series hechas).
          <span className="mt-2 flex flex-wrap gap-1.5">
            {line.split(" · ").map((part) => (
              <span key={part} className="rounded-full bg-white/10 px-2.5 py-1 type-footnote tabular-nums text-white/85 backdrop-blur-sm">{part}</span>
            ))}
          </span>
        )}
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
          <button type="button" onClick={onOpen}
            className="flex h-12 flex-1 items-center justify-center rounded-full bg-white/12 px-4 type-headline text-white backdrop-blur-md transition-colors hover:bg-white/20 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
            Ver sesión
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
    <div className={`relative flex min-h-[236px] w-full flex-col justify-end px-5 pt-6 ${action && !done ? "pb-[88px]" : "pb-6"} sm:min-h-[320px] sm:px-7`}>
      <span className="flex items-center gap-2 type-kicker text-white/80">{done && <DoneTick />}{done ? "Hecho" : kicker}</span>
      <h4 className="mt-2 line-clamp-2 break-words type-figure text-[28px] leading-[1.05] text-white sm:text-[38px]">{title}</h4>
      <p className="mt-1 line-clamp-2 type-subhead text-white/75">{line}</p>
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

type HomePR = {
  exercise_name: string;
  exercise_id?: string | null;
  weight: number;
  reps: number;
  estimated_1rm: number | null;
};
type HomeScan = { taken_at: string; physique: number | null };

/** Bloques de la referencia principal de Hoy, alimentados por récords y escaneos guardados. */
const HomeExtras = ({ userId, weekDone, weekTotal, calorieTarget, mealCount, mealsDone, onNutrition, onScan, onRecords, onWeek }: {
  userId?: string;
  weekDone: number;
  weekTotal: number;
  calorieTarget: number | null;
  mealCount: number;
  mealsDone: number;
  onNutrition: () => void;
  onScan: () => void;
  onRecords: () => void;
  onWeek: () => void;
}) => {
  const identity = useExerciseIdentity();
  const [records, setRecords] = useState<HomePR[]>([]);
  const [recordsLoaded, setRecordsLoaded] = useState(false);
  const [recordsFailed, setRecordsFailed] = useState(false);
  const [latestScan, setLatestScan] = useState<HomeScan | null>(null);
  const [scanLoaded, setScanLoaded] = useState(false);
  const [scanFailed, setScanFailed] = useState(false);

  useEffect(() => {
    let active = true;
    setRecordsLoaded(false);
    setScanLoaded(false);
    setRecordsFailed(false);
    setScanFailed(false);
    if (!userId) {
      setRecords([]); setLatestScan(null); setRecordsLoaded(true); setScanLoaded(true);
      return () => { active = false; };
    }
    void Promise.all([
      supabase.from("personal_records").select("exercise_name,weight,reps,estimated_1rm")
        .eq("user_id", userId).order("estimated_1rm", { ascending: false, nullsFirst: false }).limit(50),
      supabase.from("scan_history").select("taken_at,physique")
        .eq("user_id", userId).order("taken_at", { ascending: false }).limit(1),
    ]).then(([prResult, scanResult]) => {
      if (!active) return;
      setRecords(prResult.error ? [] : (prResult.data ?? []) as HomePR[]);
      setLatestScan(scanResult.error ? null : ((scanResult.data?.[0] as HomeScan | undefined) ?? null));
      setRecordsFailed(Boolean(prResult.error));
      setScanFailed(Boolean(scanResult.error));
      setRecordsLoaded(true);
      setScanLoaded(true);
    });
    return () => { active = false; };
  }, [userId]);

  const bestRecords = useMemo(() => {
    const seen = new Set<string>();
    const result: HomePR[] = [];
    for (const row of records) {
      const key = exerciseGroupKey(identity, { exercise_id: row.exercise_id, exercise_name: row.exercise_name });
      if (seen.has(key)) continue;
      seen.add(key); result.push(row);
      if (result.length === 3) break;
    }
    return result;
  }, [identity, records]);

  const scanDate = latestScan?.taken_at ? new Date(latestScan.taken_at.length === 10 ? `${latestScan.taken_at}T00:00:00` : latestScan.taken_at) : null;
  const scanAge = scanDate && !Number.isNaN(scanDate.getTime())
    ? Math.max(0, Math.floor((new Date(new Date().toDateString()).getTime() - new Date(scanDate.toDateString()).getTime()) / 86400000))
    : null;
  const scanLabel = scanAge === null ? "" : scanAge === 0 ? "Hoy" : scanAge === 1 ? "Ayer" : `Hace ${scanAge} días`;

  return (
    <div className="lg:col-span-2 grid gap-5">
      <div className="grid gap-3 sm:grid-cols-2">
        <button type="button" onClick={onWeek} className="surface-card flex min-h-24 items-center gap-4 p-4 text-left transition-opacity active:opacity-65 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
          <span className="flex h-11 w-11 shrink-0 items-center justify-center rounded-full bg-primary/10 text-primary"><Activity className="h-5 w-5" /></span>
          <span className="min-w-0 flex-1">
            <span className="type-subhead font-semibold">Esta semana</span>
            <span className="mt-1 block type-footnote text-muted-foreground">{weekTotal ? `${weekDone} / ${weekTotal} sesiones` : "Planifica tu primera sesión"}</span>
            {weekTotal > 0 && <span className="mt-2 block h-1.5 overflow-hidden rounded-full bg-foreground/10"><span className="block h-full rounded-full bg-primary" style={{ width: `${Math.min(100, Math.round(weekDone / weekTotal * 100))}%` }} /></span>}
          </span>
          <ChevronRight className="h-4 w-4 text-muted-foreground" />
        </button>
        <button type="button" onClick={onScan} className="surface-card flex min-h-24 items-center gap-4 p-4 text-left transition-opacity active:opacity-65 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
          <span className="flex h-11 w-11 shrink-0 items-center justify-center rounded-full bg-primary/10 text-primary"><ScanLine className="h-5 w-5" /></span>
          <span className="min-w-0 flex-1"><span className="type-subhead font-semibold">Último escáner</span><span className="mt-1 block truncate type-footnote text-muted-foreground">{!scanLoaded ? "Cargando…" : scanFailed ? "No se pudo cargar" : latestScan ? latestScan.physique != null ? `Físico ${latestScan.physique.toLocaleString("es-ES", { maximumFractionDigits: 1, minimumFractionDigits: 1 })}/10 · ${scanLabel}` : scanLabel : "Aún no has hecho tu primer escáner"}</span></span>
          <ChevronRight className="h-4 w-4 text-muted-foreground" />
        </button>
      </div>

      <section aria-labelledby="hoy-records">
        <div className="mb-2 flex items-center justify-between"><h3 id="hoy-records" className="type-headline">Mejores marcas</h3><button type="button" onClick={onRecords} className="flex items-center gap-1 type-footnote font-semibold text-muted-foreground">Ver todas <ChevronRight className="h-4 w-4" /></button></div>
        <div className="surface-card overflow-hidden">
          {!recordsLoaded ? <p className="px-4 py-5 type-footnote text-muted-foreground">Cargando tus marcas…</p> : recordsFailed ? <p className="px-4 py-5 type-footnote text-muted-foreground">No se pudieron cargar tus marcas.</p> : bestRecords.length ? bestRecords.map((row) => (
            <button type="button" key={`${row.exercise_id ?? row.exercise_name}-${row.weight}-${row.reps}`} onClick={onRecords} className="flex min-h-14 w-full items-center gap-3 border-b border-foreground/[0.06] px-4 text-left last:border-0">
              <Trophy className="h-4 w-4 shrink-0 text-primary" /><span className="min-w-0 flex-1 truncate type-subhead">{currentExerciseName(identity, { exercise_id: row.exercise_id, exercise_name: row.exercise_name })}</span><span className="shrink-0 type-subhead font-semibold tabular-nums">{kgText(Number(row.weight))} kg × {row.reps}</span><ChevronRight className="h-4 w-4 shrink-0 text-muted-foreground" />
            </button>
          )) : <button type="button" onClick={onRecords} className="flex min-h-16 w-full items-center gap-3 px-4 text-left type-footnote text-muted-foreground"><Trophy className="h-4 w-4 text-primary" />{userId ? "Registra tus entrenos para ver aquí tus mejores marcas." : "Inicia sesión para consultar tus marcas."}</button>}
        </div>
      </section>

      <section aria-labelledby="hoy-quick">
        <h3 id="hoy-quick" className="mb-2 type-headline">Accesos rápidos</h3>
        <div className="grid grid-cols-2 gap-3">
          <button type="button" onClick={onNutrition} className="surface-card flex min-h-[78px] items-center gap-3 p-4 text-left transition-opacity active:opacity-65 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
            <UtensilsCrossed className="h-5 w-5 shrink-0 text-primary" /><span className="min-w-0 flex-1"><span className="block type-subhead font-semibold">Nutrición</span><span className="mt-0.5 block truncate type-footnote text-muted-foreground">{calorieTarget ? `${mealCount ? `${mealsDone}/${mealCount} comidas` : "Objetivo"} · ${groupedInt(calorieTarget)} kcal` : "Diario y objetivos"}</span>{mealCount > 0 && <span className="mt-1.5 block h-1 overflow-hidden rounded-full bg-foreground/10"><span className="block h-full rounded-full bg-primary" style={{ width: `${Math.min(100, Math.round(mealsDone / mealCount * 100))}%` }} /></span>}</span>
          </button>
          <button type="button" onClick={onScan} className="surface-card flex min-h-[78px] items-center gap-3 p-4 text-left transition-opacity active:opacity-65 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
            <ScanLine className="h-5 w-5 shrink-0 text-primary" /><span className="min-w-0"><span className="block type-subhead font-semibold">Escáner</span><span className="mt-0.5 block truncate type-footnote text-muted-foreground">Evolución física</span></span>
          </button>
        </div>
      </section>
    </div>
  );
};

/**
 * Cifra del día (como `dayFigure` en la app): su nombre, la cifra en cifra redondeada, la unidad en gris y
 * una barra fina (comidas marcadas hoy o sesiones de la semana). Sin cifra, «Por calcular».
 */
const DayFigure = ({ label, value, unit, progress, detail, spoken, empty = "Por calcular", onClick }: {
  label: string;
  value: string | null;
  unit: string;
  progress: number | null;
  detail?: string | null;
  /** Lectura de VoiceOver de la cifra («1 de 3 esta semana»); por defecto, la cifra y su unidad. */
  spoken?: string;
  empty?: string;
  onClick: () => void;
}) => (
  <button
    type="button"
    onClick={() => { void hapticTap(); onClick(); }}
    // Cada cifra en su tarjeta (profundidad 12-2026), como las cifras de Hoy en la app nativa.
    className="surface-card flex min-h-[116px] min-w-0 flex-col items-start px-3 py-3.5 text-left transition-opacity duration-150 active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring sm:min-h-[136px] sm:px-5 sm:py-5"
    aria-label={value ? `${label}: ${spoken ?? `${value} ${unit}`}${detail ? `, ${detail}` : ""}` : `${label}: ${empty.toLocaleLowerCase("es")}`}
  >
    <span aria-hidden="true" className="max-w-full truncate type-footnote font-semibold text-muted-foreground">{label}</span>
    <span aria-hidden="true" className="mt-2 flex h-9 max-w-full items-end sm:h-11">
      {value
        // Nunca «2.3…»: la cifra va entera y, si es larga, baja un poco en pantallas estrechas
        // (como `minimumScaleFactor` en la app).
        ? <span className={cn("whitespace-nowrap type-figure text-foreground sm:text-[36px]", value.length >= 5 ? "text-[clamp(22px,8vw,32px)]" : "text-[32px]")}>{value}</span>
        : <span className="type-subhead font-semibold text-muted-foreground">{empty}</span>}
    </span>
    {/* La unidad baja de línea con la letra grande (nunca «kcal al…»). */}
    {value && <span aria-hidden="true" className="mt-1 line-clamp-2 max-w-full break-words type-footnote text-muted-foreground">{unit}</span>}
    {progress != null && (
      <span aria-hidden="true" className="mt-auto block h-1 w-full overflow-hidden rounded-full bg-foreground/10">
        <span className={`block h-full rounded-full transition-[width] duration-500 ${progress >= 1 ? "bg-primary" : "bg-foreground/85"}`} style={{ width: `${Math.round(Math.min(1, Math.max(0, progress)) * 100)}%` }} />
      </span>
    )}
  </button>
);

export default HomeOverview;
