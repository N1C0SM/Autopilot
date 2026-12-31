import { SegmentThumb } from "@/shared/components/ui/tabs";
import { useEffect, useMemo, useRef, useState, type ReactNode, type SyntheticEvent } from "react";
import { Bookmark, BookOpen, CalendarDays, Check, ChevronLeft, ChevronRight, Clock, Flame, Copy, EyeOff, MoreHorizontal, Trash2, Users, Pencil, Play, Plus, Send } from "lucide-react";
import { Button } from "@/shared/components/ui/button";
import { ListRow } from "@/shared/components/ui/list";
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuTrigger } from "@/shared/components/ui/dropdown-menu";
import type { CommunityStatus } from "@/shared/lib/communityPublishing";
import type { RoutineAsk } from "@/app/components/dashboard/RoutineLibrary";
import { twinRoutine, withFriends, type RoutineFriend, type SharedRoutine } from "@/shared/lib/routineShares";
import { ownSessions, type LibraryRoutine } from "@/shared/lib/routineLibrary";
import { cn } from "@/shared/lib/utils";
import { hapticSelection, hapticTap } from "@/shared/lib/native";
import type { DayPlan } from "@/shared/types/training";
import { formatTrainingTitle } from "@/shared/lib/trainingDisplay";
import { restLabel } from "@/shared/lib/planEditorValues";
import { coverLine, sessionLine, sessionMuscles, sessionName } from "@/shared/lib/sessionSummary";
import { ExerciseThumb } from "@/app/components/ExerciseMedia";
import { RoutinePhoto, sessionFigure } from "@/app/components/session/SessionCover";
import { isArtwork } from "@/shared/lib/exerciseArtwork";
import ExerciseFocus from "@/app/components/ExerciseFocus";
import { useExerciseMetadata } from "@/shared/hooks/useExerciseMetadata";
import { fastImage, THUMB_SIDE } from "@/shared/lib/fastImage";
import { nextPendingSession, routineSessions } from "@/shared/lib/routineOrder";
import { cleanSessionIcon } from "@/shared/lib/sessionIdentity";
import SessionIdentitySheet from "@/app/components/dashboard/SessionIdentitySheet";
import CommunityRoutines from "@/app/components/dashboard/CommunityRoutines";

interface Props {
  dayPlans: DayPlan[];
  /** Sesión que debe abrirse al entrar (la clave `day` de la sesión pulsada en «Hoy»). */
  initialDay?: string;
  /** Claves de las sesiones hechas esta semana (`day_completions.day_label`). */
  doneThisWeek?: string[];
  /** Claves de las sesiones completadas hoy. */
  doneToday?: string[];
  /** Día de la rutina que tiene un borrador de entreno recuperable. */
  resumableDay?: string | null;
  onOpenWorkout?: (day: string) => void;
  /** Cabecera: «Entrenar sin rutina» y «Ejercicios», las dos píldoras tranquilas bajo el modo del plan. */
  onEmptyWorkout?: () => void;
  onOpenLibrary?: () => void;
  /** «+» de la cabecera de Entreno: crea una rutina propia. */
  onNewRoutine?: () => void;
  /** «Editar» junto a «Esta semana» (y en el plan sin sesiones): el editor del plan. */
  onEditPlan?: () => void;
  /** Guarda el nombre y el icono de una sesión («Nombre e icono»); false si no se pudo. */
  onPersonalize?: (day: string, identity: { name: string; icon: string | null }) => Promise<boolean>;
  /** Tus rutinas guardadas: las que no están en la semana salen igual que la del plan (`own` en la app). */
  own?: LibraryRoutine[];
  onEditOwn?: (routine: LibraryRoutine) => void;
  /** Poner en tu semana, publicar, quitar de la comunidad o borrar: se confirma en `RoutineLibrary`. */
  onAskOwn?: (ask: RoutineAsk) => void;
  /** Cuáles tienes publicadas; null si aún no se puede publicar. */
  community?: CommunityStatus | null;
  /** Guarda la rutina del plan con las tuyas, con su nombre. */
  onSaveWeek?: (name: string, days: DayPlan[]) => void;
  onDuplicateOwn?: (routine: LibraryRoutine) => void;
  /** Rutinas que te ha pasado un amigo; null si aún no se puede compartir. */
  shared?: SharedRoutine[] | null;
  /** Con quién tienes cada rutina: «Con Diego». */
  friends?: RoutineFriend[];
  /** Guardarla con las tuyas (true) o descartarla. */
  onShared?: (routine: SharedRoutine, keep: boolean) => void;
  /** Lo que va bajo las rutinas. */
  routines?: ReactNode;
  /** Comunidad y aplicar plantilla: las rutinas compartidas son la misma biblioteca que iPhone. */
  userId?: string;
  /** Consejo de carga: solo con Plus o la campaña. */
  advice?: boolean;
  onTemplateApplied?: (plans: DayPlan[]) => void;
  /** Se ha guardado una rutina de Comunidad: tu lista se vuelve a leer. */
  onLibraryChange?: () => void;
}

const sessionTitle = (plan: DayPlan) =>
  plan.type === "gimnasio"
    ? formatTrainingTitle(plan.routine_name, plan.muscle_focus) || "Entrenamiento"
    : plan.sport || "Actividad";

/** Estado de la sesión en la lista: hecha esta semana, la de hoy (la que propone Hoy) o la siguiente. */
type SessionState = "done" | "today" | "next" | null;
const STATE_SPOKEN: Record<Exclude<SessionState, null>, string> = { done: "hecha esta semana", today: "para hoy", next: "siguiente" };

interface SessionRowProps {
  number: number;
  plan: DayPlan;
  state: SessionState;
  expanded: boolean;
  /** Foto de respaldo (portada propia o en caché, foto del primer ejercicio o foto de marca). */
  photo: string | null;
  muscles: string;
  /** Qué trabajas y cuánto dura, como en su portada. */
  summary: string;
  onSelect: () => void;
}

// Fila de la lista: miniatura, nombre, músculos y «6 ejercicios · ≈ 45 min», con su estado a la
// derecha («Hoy», «Hecha» o «Siguiente»). Sin días de la semana: cualquier sesión se hace el día que
// venga bien. Solo la fila abierta pide la portada con IA; las demás usan la caché o su respaldo.
const SessionRow = ({ number, plan, state, expanded, photo, muscles, summary, onSelect }: SessionRowProps) => {
  const gym = plan.type === "gimnasio";
  // La figura de su ejercicio, como la portada; sin ella, su foto.
  const figure = gym ? sessionFigure((plan.exercises ?? []).map((exercise) => exercise.name)) : null;
  const cover = figure ?? photo;
  const name = plan.day_title?.trim() || sessionName(sessionTitle(plan));
  const line = sessionLine(plan);
  const emoji = cleanSessionIcon(plan.session_icon);
  return (
    <button
      type="button"
      aria-expanded={expanded}
      aria-label={`Sesión ${number}: ${name}${muscles ? `, ${muscles}` : ""}, ${line}${state ? `, ${STATE_SPOKEN[state]}` : ""}`}
      onClick={onSelect}
      className="flex min-h-[80px] w-full items-center gap-3.5 px-4 py-3 text-left transition-colors duration-150 active:bg-accent focus-visible:bg-accent focus-visible:outline-none"
    >
      {emoji ? (
        <span aria-hidden className="flex h-14 w-14 shrink-0 items-center justify-center rounded-chip bg-secondary text-[28px] leading-none">
          {emoji}
        </span>
      ) : gym ? (
        <span aria-hidden className={cn("relative h-14 w-14 shrink-0 overflow-hidden rounded-[15px]", figure ? "tone-beige" : "bg-secondary")}>
          {/* Miniatura de 56 px: 192 px, la misma que las de ejercicio (no la portada de 1000). */}
          {cover && <img src={figure ?? fastImage(cover, THUMB_SIDE)} alt="" decoding="async" loading="lazy" className={cn("absolute inset-0 h-full w-full", figure && "cover-figure", figure || isArtwork(cover) ? "object-contain p-1" : "object-cover object-[50%_30%]")} />}
        </span>
      ) : (
        <span aria-hidden className="flex h-14 w-14 shrink-0 items-center justify-center rounded-chip bg-secondary text-primary">
          <Flame className="h-6 w-6" />
        </span>
      )}
      <span aria-hidden className="min-w-0 flex-1">
        <span className="line-clamp-2 break-words type-headline">{name}</span>
        {/* La misma línea que su portada: qué trabajas y cuánto dura. */}
        <span className="mt-0.5 line-clamp-2 type-subhead tabular-nums text-muted-foreground">{summary}</span>
      </span>
      {state === "done" ? (
        <span aria-hidden className="flex h-6 w-6 shrink-0 items-center justify-center rounded-[8px] bg-primary"><Check className="h-3.5 w-3.5 text-black" strokeWidth={3} /></span>
      ) : state === "today" ? (
        <span aria-hidden className="shrink-0 rounded-[8px] bg-secondary px-2.5 py-1 type-footnote font-semibold text-foreground">Hoy</span>
      ) : state === "next" ? (
        <span aria-hidden className="shrink-0 type-footnote font-medium text-muted-foreground">Siguiente</span>
      ) : null}
      <ChevronRight
        aria-hidden
        className={cn("h-4 w-4 shrink-0 text-muted-foreground/60 transition-transform duration-150", expanded && "rotate-90 text-primary")}
        strokeWidth={2.5}
      />
    </button>
  );
};

/**
 * Entrenar (`RoutineListView` + `TrainView` en la app): cada rutina es una portada, como en Comunidad;
 * al tocarla se abre su página con sus sesiones y, al abrir una sesión, los ejercicios y acciones.
 */
const TrainingPlanView = ({
  dayPlans, initialDay, doneThisWeek = [], doneToday = [], resumableDay = null, onOpenWorkout,
  onEmptyWorkout, onOpenLibrary, onNewRoutine, onEditPlan, onPersonalize, routines, own, onEditOwn, onAskOwn, community, onSaveWeek, onDuplicateOwn, shared, friends = [], onShared,
  userId, advice = true, onTemplateApplied, onLibraryChange,
}: Props) => {
  // La rutina en orden: solo sesiones, sin días de la semana ni días de descanso.
  const sessions = useMemo(() => routineSessions(dayPlans), [dayPlans]);
  const routineGroups = useMemo(() => {
    const groups = new Map<string, { id: string; name: string; days: DayPlan[] }>();
    for (const plan of sessions) {
      const name = plan.routine_name?.trim() || sessionTitle(plan);
      // Las sesiones del plan generado (sin routine_id: «Full body A», «B», «C») son días de una misma rutina.
      const id = plan.routine_id ? `id:${plan.routine_id}` : "plan";
      const group = groups.get(id) ?? { id, name, days: [] };
      group.days.push(plan);
      groups.set(id, group);
    }
    const plan = groups.get("plan");
    if (plan) plan.name = planRoutineName(plan.days.map((d) => d.routine_name?.trim() || sessionTitle(d)));
    return [...groups.values()];
  }, [sessions]);
  /** Todas en una lista: primero lo que está en tu semana; luego las demás, guardadas de Comunidad o hechas por ti. */
  const allGroups = useMemo(() => {
    const byId = new Map((own ?? []).map((routine) => [routine.id, routine]));
    const inPlan = new Set(sessions.map((session) => session.routine_id).filter(Boolean));
    const week = routineGroups.map((group) => ({ ...group, saved: byId.get(group.days[0]?.routine_id ?? ""), inPlan: true }));
    return [
      ...week.filter((group) => !group.saved),
      ...week.filter((group) => group.saved),
      // La que es igual a la de tu semana no sale dos veces.
      ...(own ?? []).filter((routine) => !inPlan.has(routine.id) && !twinRoutine(week.map(({ id, name, days }) => ({ id, name, sessions: days })), routine.sessions)).map((routine) => ({ id: `own:${routine.id}`, name: routine.name, days: ownSessions(routine), saved: routine as LibraryRoutine | undefined, inPlan: false })),
    ];
  }, [own, routineGroups, sessions]);
  const ask = (action: RoutineAsk["action"], routine: LibraryRoutine) => { void hapticTap(); onAskOwn?.({ action, routine }); };
  const asRoutine = (group: (typeof allGroups)[number]): LibraryRoutine => group.saved ?? { id: group.days[0]?.routine_id ?? "", name: group.name, sessions: group.days.filter((day) => day.type === "gimnasio" && (day.exercises?.length ?? 0) > 0) };
  const allSessions = allGroups.flatMap((group) => group.days);
  const next = nextPendingSession(sessions, doneThisWeek);
  const hasSession = (key?: string | null) => Boolean(key) && allSessions.some((session) => session.day === key);
  // Se abre la pedida desde «Hoy»; si no, la siguiente pendiente; si no, la primera.
  const openKeyFor = (preferred?: string | null) =>
    (hasSession(preferred) ? preferred! : next?.day ?? sessions[0]?.day) ?? null;
  // `null` = todas plegadas a propósito; `undefined` = aún sin decidir (se abre la que toca).
  const [expandedDay, setExpandedDay] = useState<string | null | undefined>(() => openKeyFor(initialDay) ?? undefined);
  const [selectedRoutineId, setSelectedRoutineId] = useState<string | null>(() => {
    const requested = sessions.find((session) => session.day === initialDay);
    if (!requested) return null;
    return routineGroups.find((group) => group.days.some((day) => day.day === requested.day))?.id ?? null;
  });
  // La vista no se desmonta al cambiar de pestaña: abre cada sesión pedida desde «Hoy», una vez.
  const applied = useRef<string | undefined>(undefined);
  useEffect(() => {
    if (applied.current === initialDay) return;
    const requested = sessions.find((session) => session.day === initialDay);
    if (!requested) return;
    applied.current = initialDay;
    setExpandedDay(requested.day);
    setSelectedRoutineId(routineGroups.find((group) => group.days.some((day) => day.day === requested.day))?.id ?? null);
  }, [initialDay, routineGroups, sessions]);
  // El plan puede llegar después de montar: si la abierta ya no existe, se abre la que toca.
  useEffect(() => {
    setExpandedDay((current) => (current === null || hasSession(current) ? current : openKeyFor(initialDay) ?? undefined));
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [dayPlans, initialDay, next?.day]);
  const [detail, setDetail] = useState<{
    name: string;
    image?: string | null;
    video?: string | null;
    series?: string;
    reps?: string;
    rest?: string;
    category?: string | null;
    type?: string | null;
    pattern?: string | null;
    stimulus?: string | null;
    load?: string | null;
  } | null>(null);
  const exerciseMetadata = useExerciseMetadata(allSessions);
  const metaMuscle = (exercise: { exercise_id: string; name: string }) =>
    (exerciseMetadata.byId[exercise.exercise_id] || exerciseMetadata.byName[exercise.name])?.muscle_group;
  /** Sesión que se está personalizando (nombre e icono). */
  const [personalizing, setPersonalizing] = useState<string | null>(null);
  const [trainTab, setTrainTab] = useState<"plan" | "community">("plan");
  const personalizePlan = sessions.find((session) => session.day === personalizing) ?? null;
  // Lo secundario de la sesión, tranquilo y al final de lo que se abre.
  const personalizeButton = (plan: DayPlan) => onPersonalize && sessions.includes(plan) && (
    <button
      type="button"
      onClick={() => { void hapticSelection(); setPersonalizing(plan.day); }}
      className="mx-auto mt-1 flex min-h-11 items-center gap-1.5 rounded-chip px-4 type-subhead font-semibold text-muted-foreground transition-opacity active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
    >
      <Pencil className="h-4 w-4" aria-hidden /> Nombre e icono
    </button>
  );
  /** Imágenes de ejercicio que fallaron al cargar: la miniatura y la ficha usan su hueco compuesto, nunca la imagen rota. */
  const [failedImages, setFailedImages] = useState<Set<string>>(new Set());
  const usableImage = (src?: string | null) => (src && !failedImages.has(src) ? src : null);
  const handleImageError = (event: SyntheticEvent) => {
    const target = event.target;
    if (!(target instanceof HTMLImageElement)) return;
    const src = target.getAttribute("src");
    if (!src) return;
    setFailedImages((prev) => (prev.has(src) ? prev : new Set(prev).add(src)));
  };

  const selectedPlan = allSessions.find((session) => session.day === expandedDay);
  const hasExercises = Boolean(selectedPlan?.exercises && selectedPlan.exercises.length > 0);
  // «Hoy» es la siguiente sesión mientras hoy no se haya entrenado (la misma que propone Hoy).
  const stateOf = (plan: DayPlan): SessionState =>
    doneThisWeek.includes(plan.day) ? "done" : next?.day === plan.day ? (doneToday.length === 0 ? "today" : "next") : null;

  // Respaldo de la foto de cada fila: la portada propia, la ya generada (caché), la foto del primer
  // ejercicio y, si no hay, la foto de marca. Nunca se pide una portada nueva por fila cerrada.
  const rowPhoto = (plan: DayPlan) => {
    if (plan.type !== "gimnasio") return null;
    if (plan.cover_url) return plan.cover_url;
    const exercises = plan.exercises ?? [];
    const first = exercises[0];
    const image = first ? (exerciseMetadata.byId[first.exercise_id] || exerciseMetadata.byName[first.name])?.image_url || first.image_url : null;
    return usableImage(image) || null;
  };

  // Estado «hecho» de la sesión elegida: misma forma y alto que la píldora de acción, en dorado y sin acción.
  const completed = (label: string) => (
    <p role="status" className="flex min-h-12 items-center justify-center gap-2 rounded-chip bg-primary/10 px-4 type-headline text-primary">
      <Check className="h-4 w-4" aria-hidden />{label}
    </p>
  );

  // Lo que se abre bajo la fila elegida, dentro de la misma tarjeta: la acción, los ejercicios y «Nombre e icono».
  const renderDetail = () => {
    if (selectedPlan?.type === "gimnasio") {
      return (
        <section aria-label={`Ejercicios de ${sessionTitle(selectedPlan)}`} className="pb-2">
          <div className="px-4 pb-2 empty:hidden">
            {doneToday.includes(selectedPlan.day) ? completed("Entrenamiento completado") : onOpenWorkout && hasExercises ? (
              <Button type="button" variant="hero" size="lg" className="w-full" onClick={() => onOpenWorkout(selectedPlan.day)}>
                <Play fill="currentColor" strokeWidth={0} aria-hidden />
                {resumableDay === selectedPlan.day ? "Continuar entreno" : "Empezar sesión"}
              </Button>
            ) : null}
          </div>
          {hasExercises ? (
            <div role="group" aria-label="Ejercicios" className="px-4">
              {selectedPlan.exercises?.map((ex, i) => {
                const metadata = exerciseMetadata.byId[ex.exercise_id] || exerciseMetadata.byName[ex.name];
                const video = metadata?.video_url || ex.video_url;
                const image = metadata?.image_url || ex.image_url;
                const category = ex.muscle_group || metadata?.muscle_group;
                const exerciseType = ex.exercise_type || metadata?.exercise_type;
                const pattern = metadata?.movement_pattern ?? null;
                const stimulus = metadata?.stimulus_type ?? null;
                const load = metadata?.load_level ?? null;
                // Su músculo y el descanso con su unidad («90 s», «2 min»), sin partir; el tipo, en la ficha.
                const info = [category, ex.rest ? `Descanso\u00a0${restLabel(ex.rest).replace(/ /g, "\u00a0")}` : null].filter(Boolean).join(" · ");

                return (
                  <ListRow
                    key={`${selectedPlan.day}-${ex.exercise_id || ex.name}-${i}`}
                    // La miniatura se mueve con su clip de técnica (sobre la foto): al tocar la fila se abre la ficha.
                    leading={<ExerciseThumb image={usableImage(image)} video={video} name={ex.name} pattern={pattern} stimulus={stimulus} load={load} muscleGroup={category} size="sm" />}
                    title={<span className="line-clamp-2 whitespace-normal">{ex.name}</span>}
                    subtitle={info ? <span className="line-clamp-2">{info}</span> : undefined}
                    value={<span className="tabular-nums">{`${ex.series}\u00a0×\u00a0${ex.reps}`}</span>}
                    chevron
                    onClick={() =>
                      setDetail({
                        name: ex.name,
                        image,
                        video,
                        series: ex.series ? String(ex.series) : undefined,
                        reps: ex.reps ? String(ex.reps) : undefined,
                        rest: ex.rest,
                        category,
                        type: exerciseType,
                        pattern,
                        stimulus,
                        load,
                      })
                    }
                  />
                );
              })}
            </div>
          ) : (
            <p className="px-4 pb-2 type-subhead text-muted-foreground">Añade sus ejercicios con «Editar» y empiézala cuando quieras.</p>
          )}
          {personalizeButton(selectedPlan)}
        </section>
      );
    }
    if (selectedPlan?.type === "actividad") {
      return (
        <section aria-label={`Detalle de ${sessionTitle(selectedPlan)}`} className="pb-2">
          <div className="px-4 pb-2 empty:hidden">
            {doneToday.includes(selectedPlan.day) ? completed("Actividad completada") : onOpenWorkout ? (
              <Button type="button" variant="hero" size="lg" className="w-full" onClick={() => onOpenWorkout(selectedPlan.day)}>
                Empezar actividad
              </Button>
            ) : null}
          </div>
          <ListRow icon={<Flame className="text-muted-foreground" />} title="Intensidad" value={selectedPlan.intensity || "Libre"} />
          <ListRow icon={<Clock className="text-muted-foreground" />} title="Duración" value={selectedPlan.duration || "Libre"} />
          {personalizeButton(selectedPlan)}
        </section>
      );
    }
    return null;
  };

  type Group = (typeof allGroups)[number];
  const opened = allGroups.find((group) => group.id === selectedRoutineId);
  /** La lista y la página de una rutina son dos sitios: se entra por arriba y se vuelve a donde estabas. */
  const top = useRef<HTMLDivElement>(null);
  const openRoutine = (group: Group | null) => {
    void hapticSelection();
    setSelectedRoutineId(group?.id ?? null);
    setExpandedDay(group ? (group.days.find((day) => !doneThisWeek.includes(day.day)) ?? group.days[0])?.day ?? null : null);
    requestAnimationFrame(() => top.current?.scrollIntoView?.({ block: "start" }));
  };
  // Las que se pueden hacer, como en Hoy: una sesión aún sin ejercicios no cuenta en la semana.
  const progressOf = (group: Group) => {
    const doable = group.days.filter((day) => day.type !== "gimnasio" || (day.exercises?.length ?? 0) > 0);
    return { total: doable.length, done: doable.filter((day) => doneThisWeek.includes(day.day)).length, exercises: group.days.reduce((count, day) => count + (day.exercises?.length ?? 0), 0) };
  };
  /** «En tu semana · 1 de 3», «En revisión» o nada (`status` en la app). */
  const statusOf = (group: Group) => {
    const { done, total } = progressOf(group);
    return [
      withFriends(friends, group.saved?.id ?? group.days[0]?.routine_id),
      group.saved && community?.routines[group.saved.id] === "review" ? "En revisión" : "",
      group.inPlan ? `En tu semana · ${done} de ${total}` : done > 0 ? `${done} de ${total} esta semana` : "",
    ].filter(Boolean).join(" · ");
  };

  const renderMenu = (group: Group) => (
    <>
                {group.saved && (
        <DropdownMenu>
          <DropdownMenuTrigger aria-label={`Más acciones de ${group.name}`} className="grid h-11 w-11 shrink-0 place-items-center rounded-[14px] text-foreground transition-opacity active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"><MoreHorizontal className="h-5 w-5" aria-hidden="true" /></DropdownMenuTrigger>
          <DropdownMenuContent align="end">
            {!group.inPlan && <DropdownMenuItem onSelect={() => ask("apply", group.saved!)}><CalendarDays className="h-4 w-4" aria-hidden="true" />Poner en mi semana</DropdownMenuItem>}
            {shared && <DropdownMenuItem onSelect={() => ask("share", asRoutine(group))}><Send className="h-4 w-4" aria-hidden="true" />Compartir con un amigo</DropdownMenuItem>}
{community && (community.routines[group.saved.id] === "review"
              ? <DropdownMenuItem onSelect={() => ask("unpublish", group.saved!)}><Users className="h-4 w-4" aria-hidden="true" />En revisión: retirar</DropdownMenuItem>
              : community.routines[group.saved.id] === "public"
                ? <>
                  <DropdownMenuItem onSelect={() => ask("publish", group.saved!)}><Users className="h-4 w-4" aria-hidden="true" />Actualizar en la comunidad</DropdownMenuItem>
                  <DropdownMenuItem onSelect={() => ask("unpublish", group.saved!)}><EyeOff className="h-4 w-4" aria-hidden="true" />Quitar de la comunidad</DropdownMenuItem>
                </>
                : <DropdownMenuItem onSelect={() => ask("publish", group.saved!)}><Users className="h-4 w-4" aria-hidden="true" />Publicar en la comunidad</DropdownMenuItem>)}
            <DropdownMenuItem onSelect={() => { void hapticTap(); onEditOwn?.(group.saved!); }}><Pencil className="h-4 w-4" aria-hidden="true" />Editar</DropdownMenuItem>
            <DropdownMenuItem onSelect={() => onDuplicateOwn?.(group.saved!)}><Copy className="h-4 w-4" aria-hidden="true" />Hacer una copia</DropdownMenuItem>
            <DropdownMenuItem className="text-destructive focus:text-destructive" onSelect={() => ask("delete", group.saved!)}><Trash2 className="h-4 w-4" aria-hidden="true" />Borrar</DropdownMenuItem>
          </DropdownMenuContent>
        </DropdownMenu>
      )}
      {!group.saved && (onEditPlan || onSaveWeek) && (
        <DropdownMenu>
          <DropdownMenuTrigger aria-label={`Más acciones de ${group.name}`} className="grid h-11 w-11 shrink-0 place-items-center rounded-[14px] text-foreground transition-opacity active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"><MoreHorizontal className="h-5 w-5" aria-hidden="true" /></DropdownMenuTrigger>
          <DropdownMenuContent align="end">
            {onEditPlan && <DropdownMenuItem onSelect={() => { void hapticTap(); onEditPlan(); }}><Pencil className="h-4 w-4" aria-hidden="true" />Editar</DropdownMenuItem>}
            {shared && <DropdownMenuItem onSelect={() => ask("share", asRoutine(group))}><Send className="h-4 w-4" aria-hidden="true" />Compartir con un amigo</DropdownMenuItem>}
{onSaveWeek && !twinRoutine(own ?? [], group.days) && <DropdownMenuItem onSelect={() => { void hapticTap(); onSaveWeek(group.name, group.days); }}><Bookmark className="h-4 w-4" aria-hidden="true" />Guardar en mis rutinas</DropdownMenuItem>}
          </DropdownMenuContent>
        </DropdownMenu>
      )}
    </>
  );

  /** Una rutina en la lista: su portada, como en Comunidad. */
  const renderCard = (group: Group) => {
    const { done, total, exercises } = progressOf(group);
    const names = [...new Set(group.days.map((day) => day.day_title?.trim() || sessionName(sessionTitle(day))))].slice(0, 4).join(", ");
    const status = statusOf(group);
    return (
      <li key={group.id} className="relative">
        <button type="button" onClick={() => openRoutine(group)}
          aria-label={`${group.name}, ${total} sesiones, ${exercises} ejercicios, ${done} de ${total} esta semana`}
          className="surface-card block h-full w-full overflow-hidden text-left transition-opacity active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
          <RoutinePhoto url={group.days[0]?.cover_url} days={group.days} className="h-[136px]" />
          <span className="block p-4 pr-14 pt-2.5">
            <span className="block type-title2">{group.name}</span>
            <span className="mt-0.5 block type-subhead text-muted-foreground">{group.days.length} {group.days.length === 1 ? "sesión" : "sesiones"}{names && ` · ${names}`}</span>
            {status && <span className="mt-1 block type-footnote tabular-nums text-muted-foreground">{status}</span>}
          </span>
        </button>
        <div className="absolute bottom-2 right-2">{renderMenu(group)}</div>
      </li>
    );
  };

  /** La página de una rutina: su portada, su semana y sus sesiones (`RoutineDetailScreen` en la app). */
  const renderRoutine = (group: Group) => {
    const { exercises } = progressOf(group);
    const status = statusOf(group);
    return (
      <section aria-label={group.name} className="flex flex-col gap-5 lg:grid lg:grid-cols-[minmax(0,1fr)_minmax(0,1.5fr)] lg:items-start lg:gap-x-8">
        <div className="flex items-center justify-between lg:col-span-2">
          <button type="button" data-tour="planBack" onClick={() => openRoutine(null)} className="-ml-2 flex min-h-11 items-center gap-1 rounded-[14px] pl-1 pr-3 type-body transition-opacity active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
            <ChevronLeft className="h-5 w-5" aria-hidden="true" />Mis rutinas
          </button>
          {renderMenu(group)}
        </div>
        <div className="surface-card overflow-hidden">
          <RoutinePhoto url={group.days[0]?.cover_url} days={group.days} className="h-[150px] lg:h-[210px]" />
          <div className="p-4">
            <h2 className="type-large-title">{group.name}</h2>
            <p className="mt-1 type-subhead tabular-nums text-muted-foreground">{group.days.length} {group.days.length === 1 ? "sesión" : "sesiones"} · {exercises} {exercises === 1 ? "ejercicio" : "ejercicios"}</p>
            {status && <p className="mt-1 type-footnote tabular-nums text-muted-foreground">{status}</p>}
          </div>
        </div>
        <ul data-session-list aria-label="Sesiones" className="surface-card overflow-hidden">
          {group.days.map((session, index) => {
            const expanded = expandedDay === session.day;
            return <li key={session.day} className="relative">
              {index > 0 && <span aria-hidden="true" className="absolute left-[86px] right-4 top-0 sep-t" />}
              <SessionRow
                number={index + 1}
                plan={session}
                state={stateOf(session)}
                expanded={expanded}
                photo={rowPhoto(session)}
                muscles={sessionMuscles(session, metaMuscle)}
                summary={coverLine(session, metaMuscle)}
                onSelect={() => {
                  void hapticSelection();
                  setExpandedDay((current) => (current === session.day ? null : session.day));
                }}
              />
              {expanded && renderDetail()}
            </li>;
          })}
        </ul>
      </section>
    );
  };

  return (
    // La columna centrada de 680 de Hoy y Nutrición, también en la web ancha (= Mac).
    <div ref={top} className="mx-auto flex w-full max-w-[680px] scroll-mt-24 flex-col gap-5 lg:max-w-none" onErrorCapture={handleImageError}>
      <h2 className="sr-only">Entrenar</h2>

      {/* Las secciones y sus dos botones, en la misma línea. */}
      {!opened && <div className="flex items-center gap-2">
      <div role="tablist" aria-label="Secciones de Entreno" className="relative flex h-11 min-w-0 flex-1 items-center gap-1 rounded-full lg:mr-auto lg:max-w-[420px] bg-[hsl(var(--segment-track,var(--secondary)))] p-1">
        <SegmentThumb />
        {([ ["plan", "Mis rutinas"], ["community", "Comunidad"] ] as const).map(([id, label]) => (
          <button key={id} type="button" role="tab" data-tour={id === "community" ? "trainTab" : "planTab"} aria-selected={trainTab === id} onClick={() => { void hapticSelection(); setTrainTab(id); setSelectedRoutineId(null); }}
            className={cn("relative h-full flex-1 rounded-full px-3 type-subhead transition-colors duration-200", trainTab === id ? "font-semibold text-foreground" : "text-muted-foreground hover:text-foreground")}>
            {label}
          </button>
        ))}
      </div>
              {onNewRoutine && <button type="button" data-tour="newRoutine" aria-label="Crear rutina" onClick={() => { void hapticTap(); onNewRoutine(); }} className="grid h-11 w-11 place-items-center rounded-full bg-card text-foreground transition-colors active:bg-accent focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"><Plus className="h-5 w-5" aria-hidden="true" /></button>}
        <DropdownMenu>
          <DropdownMenuTrigger asChild><button type="button" aria-label="Más opciones de Entreno" onClick={() => void hapticSelection()} className="grid h-11 w-11 place-items-center rounded-full bg-card text-foreground transition-colors active:bg-accent focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"><MoreHorizontal className="h-5 w-5" aria-hidden="true" /></button></DropdownMenuTrigger>
          <DropdownMenuContent align="end">
            {onEmptyWorkout && <DropdownMenuItem onSelect={() => { void hapticTap(); onEmptyWorkout(); }}><Play className="h-4 w-4" aria-hidden="true" />Entrenar sin rutina</DropdownMenuItem>}
            {onOpenLibrary && <DropdownMenuItem onSelect={() => { void hapticTap(); onOpenLibrary(); }}><BookOpen className="h-4 w-4" aria-hidden="true" />Biblioteca de ejercicios</DropdownMenuItem>}
            {onEditPlan && <DropdownMenuItem onSelect={() => { void hapticTap(); onEditPlan(); }}><Pencil className="h-4 w-4" aria-hidden="true" />Editar mi semana</DropdownMenuItem>}
          </DropdownMenuContent>
        </DropdownMenu>
      </div>}

      {trainTab === "plan" ? <>

      {!opened && (shared ?? []).length > 0 && (
        <ul aria-label="Te han pasado" className="grid gap-3 lg:grid-cols-2 xl:grid-cols-3">
          {shared!.map((routine) => (
            <li key={routine.id} className="surface-card overflow-hidden">
              <RoutinePhoto url={routine.cover_url} days={routine.days} className="h-[136px]" />
              <div className="p-4 pt-2.5">
                <h2 className="type-title2">{routine.name}</h2>
                <p className="mt-0.5 type-subhead text-muted-foreground">{`${routine.from_name} te pasa esta rutina · ${routine.days.length} ${routine.days.length === 1 ? "sesión" : "sesiones"}`}</p>
                <div className="mt-3 grid grid-cols-2 gap-2">
                  <Button type="button" className="h-11" onClick={() => { void hapticTap(); onShared?.(routine, true); }}>Guardar</Button>
                  <Button type="button" variant="secondary" className="h-11" onClick={() => { void hapticTap(); onShared?.(routine, false); }}>Ahora no</Button>
                </div>
              </div>
            </li>
          ))}
        </ul>
      )}
      {opened ? renderRoutine(opened) : allGroups.length > 0 ? (
        <ul aria-label="Mis rutinas" className="grid gap-3 lg:grid-cols-2 xl:grid-cols-3">{allGroups.map(renderCard)}</ul>
      ) : (
        // Plan sin sesiones: tarjeta sin borde con su icono en dorado y el siguiente paso (como la app).
        <div className="flex min-h-[190px] flex-col items-center justify-center rounded-sheet bg-card px-5 py-6 text-center">
          <span aria-hidden className="grid h-[54px] w-[54px] place-items-center rounded-full bg-secondary text-foreground">
            <CalendarDays className="h-[26px] w-[26px]" strokeWidth={1.75} />
          </span>
          <p className="mt-4 type-headline">Tu plan aún no tiene sesiones</p>
          <p className="mt-1.5 max-w-[32ch] type-subhead text-muted-foreground">Edita tu rutina para añadir tus sesiones.</p>
          {onEditPlan && (
            <Button type="button" variant="secondary" className="mt-5" onClick={() => { void hapticTap(); onEditPlan(); }}>
              Editar mi semana
            </Button>
          )}
        </div>
      )}

      {!opened && routines}

      </> : userId && onTemplateApplied ? <CommunityRoutines userId={userId} own={own} onApplied={onTemplateApplied} onSaved={onLibraryChange} /> : null}

      {/* El ejercicio a pantalla completa: nada más alrededor */}
      <ExerciseFocus
        advice={advice}
        exercise={detail ? {
          name: detail.name,
          image: usableImage(detail.image),
          video: detail.video,
          series: detail.series,
          reps: detail.reps,
          rest: detail.rest,
          muscleGroup: detail.category,
          exerciseType: detail.type,
          pattern: detail.pattern,
          stimulus: detail.stimulus,
          load: detail.load,
        } : null}
        onClose={() => setDetail(null)}
      />
      {onPersonalize && (
        <SessionIdentitySheet
          plan={personalizePlan}
          number={personalizePlan ? sessions.indexOf(personalizePlan) + 1 : 0}
          onOpenChange={(open) => { if (!open) setPersonalizing(null); }}
          onSave={(identity) => onPersonalize(personalizePlan!.day, identity)}
        />
      )}
    </div>
  );
};

export default TrainingPlanView;

/** Nombre de la rutina del plan generado: «Full body A/B/C» → «Full body»; si no comparten nombre, «Mi plan». */
function planRoutineName(names: string[]): string {
  const stem = (raw: string) => raw.trim().replace(/\s+([A-Za-z]|\d+)$/, "");
  const stems = new Set(names.map((n) => stem(n).toLocaleLowerCase("es")).filter(Boolean));
  return stems.size === 1 && names[0] && stem(names[0]) ? stem(names[0]) : "Mi rutina";
}
