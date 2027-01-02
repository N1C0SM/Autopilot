import { dayKcal } from "@/shared/lib/dayKcal";
import { readMealsDone as readMealsDoneFor } from "@/shared/lib/mealsDone";
import { useCallback, useEffect, useRef, useState, type CSSProperties, type ReactNode, type MouseEvent, type TouchEvent } from "react";
import { CalendarDays, Camera, Clock, Dumbbell, Flame, Play } from "lucide-react";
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
import ResponsiveSheet from "@/app/components/dashboard/ResponsiveSheet";
import GreetingHeader from "@/app/components/dashboard/GreetingHeader";
import { HomeNutritionCard, HomeScanCard } from "@/app/components/dashboard/HomeCards";
import { homeGreeting, type HomeMoment } from "@/shared/lib/greetings";
import { ExerciseThumb } from "@/app/components/ExerciseMedia";
import { coverFigures, SessionCover } from "@/app/components/session/SessionCover";
import { prefetchMedia } from "@/app/components/ExerciseLoop";
import { todayMedia } from "@/shared/lib/mediaPrefetch";
import { beginFirstImage } from "@/shared/lib/mediaTiming";
import { ListGroup, ListRow } from "@/shared/components/ui/list";
// Músculos y duración de la sesión: la misma regla que Entrenar (`sessionSummary.ts`).
import { countLabel as plural, coverLine } from "@/shared/lib/sessionSummary";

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
  /** Abre el escáner (Progreso → Cuerpo). */
  onOpenScan?: () => void;
  /** «Ver plan» y la cifra de Sesiones: abre Entrenar (la rutina con lo hecho esta semana). */
  onOpenPlan?: () => void;
  /** «Editar mi semana» en la tarjeta de un plan sin sesiones: abre el editor de la rutina. */
  onEditRoutine?: () => void;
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
  onOpenScan,
  onOpenPlan,
  onEditRoutine,
  macros,
  completedDays = [],
  completedToday = false,
  trainedDates = [],
  profileName,
  onUpgrade,
  doneByDate = {},
  nutrition = false,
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
  // Si cambia el día con la web abierta, se vuelve a hoy: no se queda en «Ayer» (`startNewDay` en la app).
  const [shownDay, setShownDay] = useState(() => localDate(now));
  useEffect(() => {
    const check = () => {
      const today = localDate(new Date());
      if (document.visibilityState !== "visible" || today === shownDay) return;
      setShownDay(today);
      setSelectedKey(today);
      readMealsDone();
      // Lo hecho «hoy» se vuelve a leer, como al volver a la pestaña.
      window.dispatchEvent(new Event("focus"));
    };
    const timer = window.setInterval(check, 60_000);
    document.addEventListener("visibilitychange", check);
    return () => { window.clearInterval(timer); document.removeEventListener("visibilitychange", check); };
  }, [shownDay, readMealsDone]);
  const selected = week.find((day) => day.key === selectedKey) ?? week[todayIndex];
  const previousIndex = useRef(selected.index);
  const [slideFrom, setSlideFrom] = useState<"left" | "right" | null>(null);
  const [slideStart, setSlideStart] = useState(0);
  const [announce, setAnnounce] = useState("");
  const trained = new Set(trainedDates);

  // Al terminar se vuelve a hoy, aunque el entreno se abriera desde la portada de otro día.
  useEffect(() => {
    if (completedToday) setSelectedKey(localDate(new Date()));
  }, [completedToday]);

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

  const pendingDays = new Set(sessions.filter((session) => !completedDays.includes(session.day)).map((session) => session.day));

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
        ? { kind: "rest", title: "Descanso", line: `${planName(planned)} ya está hecha esta semana.` }
        : { kind: "session", plan: planned, status: "start" };
    }
    return { kind: "rest", title: "Descanso", line: "Recuperar también forma parte del plan." };
  };
  const card = cardFor(selected);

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

  const selectDay = (day: WeekDay, dragged = 0) => {
    if (day.key === selected.key) return;
    void hapticSelection();
    setSlideStart(Math.abs(dragged));
    setSlideFrom(day.index > previousIndex.current ? "right" : "left");
    previousIndex.current = day.index;
    setSelectedKey(day.key);
    setAnnounce(`${dayTitle(day, todayIndex)}: ${cardSummary(cardFor(day))}`);
  };

  // Deslizar la tarjeta: sigue al dedo y pasa de día, como en la app. Al arrastrar no se pulsa nada.
  const settle = (card: HTMLElement) => { card.style.transform = ""; card.style.opacity = ""; card.style.removeProperty("--parallax"); };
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
      const far = Math.min(Math.abs(d.dx) / e.currentTarget.offsetWidth, 1);
      e.currentTarget.style.transform = `translateX(${d.dx}px) scale(${1 - far * 0.08})`;
      e.currentTarget.style.opacity = String(1 - far * 0.35);
      e.currentTarget.style.setProperty("--parallax", `${(d.dx / e.currentTarget.offsetWidth) * 60}px`);
    },
    onTouchEnd: (e: TouchEvent<HTMLDivElement>) => {
      const { dx, moved } = drag.current;
      if (!moved) return;
      const next = week[selected.index + (dx < 0 ? 1 : -1)];
      if (next && Math.abs(dx) > 60) { selectDay(next, dx); return; }
      e.currentTarget.style.transition = "transform 0.5s cubic-bezier(0.32, 0.72, 0, 1), opacity 0.5s";
      settle(e.currentTarget);
    },
    onTouchCancel: (e: TouchEvent<HTMLDivElement>) => { settle(e.currentTarget); },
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
          const planned = pendingDays.has(day.planKey);
          return (
            <button
              type="button"
              onClick={() => selectDay(day)}
              aria-pressed={isSelected}
              data-tour={day.isToday ? "today" : undefined}
              aria-label={`${day.name} ${day.day}${day.isToday ? ", hoy" : ""}${done ? ", entrenaste" : ""}`}
              key={day.key}
              className="flex min-w-0 flex-1 justify-center transition-transform duration-150 active:scale-95 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
            >
              {/* Entrenado: el acento, lleno. Por hacer: un círculo suave. Elegido: la ficha con relieve. */}
              <span className={cn("flex w-full max-w-[60px] flex-col items-center gap-[7px] rounded-[16px] py-2", isSelected && "here")}>
                <span className={cn("type-caption1 font-semibold", !isSelected && "text-muted-foreground")}>{day.letter}</span>
                <span className={cn("flex h-[38px] w-[38px] items-center justify-center rounded-full type-callout font-bold tabular-nums", done ? "bg-[hsl(var(--brand))] text-black" : planned ? "bg-foreground/10" : !day.isToday && !isSelected && "text-muted-foreground")}
                  style={day.isToday && !done ? { boxShadow: "inset 0 0 0 2px hsl(var(--brand))" } : undefined}>{day.day}</span>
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
          data-tour="day"
          // Entra desde donde la dejó el dedo, no otra vez desde el borde.
          style={slideFrom ? { "--tw-enter-translate-x": `calc(${slideFrom === "right" ? "" : "-1 * "}(100% - ${slideStart}px))` } as CSSProperties : undefined}
          className={cn(
            "touch-pan-y",
            slideFrom && "day-in animate-in fade-in-50 zoom-in-95 motion-reduce:animate-none",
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
              day={selected.isToday ? undefined : dayTitle(selected, todayIndex)}
              plan={card.plan}
              figure={coverFigures(sessions)[card.plan.day] ?? coverFigures([card.plan])[card.plan.day]}
              status={card.status}
              detail={card.detail}
              next={selected.isToday && card.status === "done" ? todayPlan ?? undefined : undefined}
              onAction={runCardAction}
              onDiscard={card.status === "resume" ? () => { void hapticTap(); discardWorkout(); } : undefined}
            />
          ) : (
            <CalmCard
              day={selected.isToday ? undefined : dayTitle(selected, todayIndex)}
              next={card.kind === "trained" && selected.isToday ? todayPlan ?? undefined : undefined}
              title={card.kind === "empty" ? "Sin sesiones" : card.kind === "trained" ? (selected.isToday ? "Hoy ya has entrenado" : "Entrenaste") : card.title}
              figure={card.kind === "empty" ? "Press banca" : card.kind === "trained" ? "Movilidad torácica" : card.title === "Descanso" ? REST_FIGURES[week.findIndex((day) => day.key === selected.key) % REST_FIGURES.length] : "Respiración 90 90"}
              line={card.kind === "empty" ? "Edita tu rutina para añadir tus sesiones." : card.line}
              done={card.kind === "trained"}
              action={card.kind === "empty" && onEditRoutine ? (
                <button type="button" onClick={() => { void hapticTap(); onEditRoutine(); }}
                  className="btn-gold flex h-12 flex-1 items-center justify-center gap-2 rounded-full bg-primary type-headline text-primary-foreground transition-transform duration-150 active:scale-[0.98] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
                  Editar mi semana
                </button>
              ) : undefined}
            />
          )}
        </div>
      </section>

      <HomeExtras
        userId={userId}
        calorieTarget={calorieTarget}
        macros={macros && !macroError ? macros : null}
        mealCount={meals.length}
        mealsDone={doneMealCount}
        onNutrition={() => onNavigate("nutrition")}
        onScan={onOpenScan}
        offersPlus={Boolean(onUpgrade)}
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
 * La portada del día (como `sessionCard` en la app). Solo informa: el entreno empieza únicamente con su botón, nunca al
 * deslizar o rozar la tarjeta. Hecha, enseña lo de hoy y, debajo, lo próximo.
 */
const SessionCard = ({ day, plan, status, detail, next, figure, onAction, onDiscard }: {
  day?: string;
  plan: DayPlan;
  status: "start" | "resume" | "done";
  detail?: string;
  next?: DayPlan;
  /** El ejercicio que la representa, distinto en cada sesión de la semana. */
  figure?: string;
  onAction: () => void;
  onDiscard?: () => void;
}) => {
  const gym = plan.type === "gimnasio", name = planName(plan), done = status === "done";
  return (
    <div role="group" aria-label={`${planTitle(plan)}${done ? ", hecha" : ""}`} className="space-y-3">
      <SessionCover day={day} name={name} line={done ? doneLine("Completado.", next) : detail ?? coverLine(plan)} exercises={figure ? [figure] : []} done={done}>
        {!done && (
          <div className="flex items-center gap-2">
            <Button size="lg" data-tour="start" className="flex-1" onClick={onAction} aria-label={`${status === "resume" ? "Continuar" : gym ? "Empezar" : "Ver la actividad"} ${name}`}>
              {status === "resume" ? "Continuar" : gym ? "Empezar" : "Ver actividad"}
            </Button>
            {onDiscard && <Button size="lg" variant="secondary" data-soft className="flex-1" onClick={onDiscard}>Descartar</Button>}
          </div>
        )}
      </SessionCover>
    </div>
  );
};

/** Con lo de hoy hecho, lo próximo en la misma línea: «Completado. Lo próximo, Pull.» (`doneLine` en la app). */
const doneLine = (line: string, next?: DayPlan) => (next ? `${line} Lo próximo, ${planName(next)}.` : line);

/** Cada descanso con su figura: dos seguidos no son la misma portada (`restFigures` en la app). */
const REST_FIGURES = ["Paseo suave", "Respiración 90 90", "Movilidad torácica"];

/** Descanso, semana completa o entreno hecho: la misma portada, con una figura de recuperación (`calmCard` en la app). */
const CalmCard = ({ day, title, line, figure, done = false, action, next }: { day?: string; title: string; line: string; figure: string; done?: boolean; action?: ReactNode; next?: DayPlan }) => (
  <div className="space-y-3">
    <SessionCover day={day} name={title} line={doneLine(line, next)} exercises={[figure]} done={done}>{!done && action ? <div className="flex">{action}</div> : null}</SessionCover>
  </div>
);

/** Debajo de la sesión, lo importante del día: nutrición (con lo que añade Plus) y escáner (`HomeDashboardExtras` en la app). */
const HomeExtras = ({ userId, calorieTarget, macros, mealCount, mealsDone, onNutrition, onScan, offersPlus }: {
  offersPlus: boolean;
  userId?: string;
  calorieTarget: number | null;
  macros: Macros | null;
  mealCount: number;
  mealsDone: number;
  onNutrition: () => void;
  onScan?: () => void;
}) => {
  return (
    <div className="grid gap-3.5 lg:content-start">
      <HomeNutritionCard kcal={calorieTarget} macros={macros} mealsDone={mealsDone} mealCount={mealCount} offersPlus={offersPlus} onClick={onNutrition} />
      {onScan && <HomeScanCard userId={userId} onClick={onScan} />}
    </div>
  );
};

export default HomeOverview;
