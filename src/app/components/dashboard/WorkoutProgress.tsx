import { useExerciseImages } from "@/shared/hooks/useExerciseImages";
import { useExerciseIdentity } from "@/shared/hooks/useExerciseIdentity";
import { currentExerciseName } from "@/shared/lib/exerciseIdentity";
import { useEffect, useMemo, useRef, useState, type ReactNode } from "react";
import { ChevronLeft, ChevronRight, WifiOff } from "lucide-react";
import { ProgressHero } from "@/app/components/progress/ProgressHero";
import { ExerciseThumb } from "@/app/components/ExerciseMedia";
import { Button } from "@/shared/components/ui/button";
import { EmptyState } from "@/shared/components/ui/empty-state";
import { Spinner } from "@/shared/components/ui/spinner";
import { hapticSelection, hapticTap } from "@/shared/lib/native";
import { supabase } from "@/shared/integrations/supabase/client";
import { buildExerciseHistory, exerciseRecord, type ExerciseHistoryEntry, type WorkoutLogRecord } from "@/shared/lib/workoutMetrics";
import { kgText } from "@/shared/lib/workoutSummaryFormat";
import { readScreen, writeScreen } from "@/shared/lib/screenCache";
import { HabitProgressSection } from "@/app/components/habit/HabitProgressSection";
import { HABIT_DAYS_CACHE } from "@/app/components/habit/StreakFlame";
import ExerciseProgressChart from "@/app/components/dashboard/ExerciseProgressChart";

interface Props {
  userId: string;
  compact?: boolean;
  /** «Empezar a entrenar» desde la portada sin entrenos (como `onNavigate(.train)` en la app). */
  onGoTrain?: () => void;
}

/** Caché de pantalla de Fuerza: al volver se pinta lo último visto y la red refresca por detrás (como la app). */
const STRENGTH_CACHE = "progress-strength";

/** Tu mejor 1RM estimado de un ejercicio. */
const bestOf = (list: ExerciseHistoryEntry[]) => Math.max(0, ...list.map((entry) => entry.bestEstimated1RmKg ?? 0));

/** Tu serie más larga, para lo que se hace sin kilos. */
const topRepsOf = (list: ExerciseHistoryEntry[]) => Math.max(0, ...list.map((entry) => entry.topReps ?? 0));

/** «1 sesión» / «12 sesiones». */
const sessionsText = (n: number) => `${n} ${n === 1 ? "sesión" : "sesiones"}`;

const WorkoutProgress = ({ userId, compact = false, onGoTrain }: Props) => {
  // La biblioteca manda: los nombres guardados en los registros se resuelven a su ficha actual.
  const identity = useExerciseIdentity();
  // Primer fotograma desde la caché: sin el AP girando cada vez que se vuelve a Progreso.
  const [cachedRows] = useState(() => readScreen<WorkoutLogRecord[]>(userId, STRENGTH_CACHE));
  const painted = useRef(cachedRows !== null);
  const [logs, setLogs] = useState<WorkoutLogRecord[] | null>(cachedRows);
  const [loading, setLoading] = useState(cachedRows === null);
  const [loadError, setLoadError] = useState(false);
  const [reload, setReload] = useState(0);

  useEffect(() => {
    let active = true;
    const loadHistory = async () => {
      // Con algo ya pintado (caché o carga anterior) la red refresca por detrás, sin volver al AP.
      if (!painted.current) setLoading(true);
      setLoadError(false);
      const { data, error } = await supabase
        .from("workout_logs")
        .select("exercise_name, logged_at, sets_completed")
        .eq("user_id", userId)
        .order("logged_at", { ascending: false })
        .limit(500);

      if (!active) return;
      if (error) {
        // Sin red pero con lo último visto: se queda en pantalla. Sin nada, el aviso con «Reintentar», como en la app.
        if (!painted.current) setLoadError(true);
      } else {
        const rows = (data || []) as WorkoutLogRecord[];
        writeScreen(userId, STRENGTH_CACHE, rows);
        painted.current = true;
        setLogs(rows);
      }
      setLoading(false);
    };
    void loadHistory();
    return () => {
      active = false;
    };
  }, [userId, reload]);

  // Mismo nombre actual para el historial viejo y el nuevo (un renombre no parte el ejercicio en dos).
  const historyByExercise = useMemo(
    () => buildExerciseHistory((logs ?? []).map((log) => ({ ...log, exercise_name: currentExerciseName(identity, log) }))),
    [logs, identity],
  );

  // Primero los ejercicios con 2+ sesiones (tienen gráfica), luego el resto; alfabético dentro.
  const exercises = useMemo(
    () => Object.keys(historyByExercise).sort((a, b) => {
      const ga = historyByExercise[a].length > 1 ? 0 : 1;
      const gb = historyByExercise[b].length > 1 ? 0 : 1;
      return ga - gb || a.localeCompare(b, "es");
    }),
    [historyByExercise],
  );
  const exerciseImages = useExerciseImages(exercises);
  const fill = compact ? "flex flex-1 flex-col" : undefined;

  // Las marcas (sin kilos, las repeticiones), los ejercicios con más historial primero.
  const allMarks = exercises.filter((exercise) => exerciseRecord(historyByExercise[exercise]).label);
  // La mejor de todas, por 1RM estimado: la del widget.
  const topMark = [...allMarks].sort((a, b) => bestOf(historyByExercise[b]) - bestOf(historyByExercise[a]) || topRepsOf(historyByExercise[b]) - topRepsOf(historyByExercise[a]))[0];

  return (
    <div
      role="region"
      aria-label="Progresión por ejercicio"
      className={compact ? "flex min-h-0 flex-1 flex-col overflow-y-auto overscroll-contain" : "flex flex-col"}
    >
      {!loading && !loadError && exercises.length > 0 && (
        // Tu cuerpo por niveles, y los dos widgets: marcas (cada una con su evolución dentro) y logros.
        <div className="flex shrink-0 flex-col gap-3 pb-3 lg:grid lg:grid-cols-[minmax(0,1.15fr)_minmax(0,1fr)] lg:items-stretch lg:gap-4">
          <HabitProgressSection userId={userId} history={historyByExercise}
            mark={topMark && { name: topMark, text: exerciseRecord(historyByExercise[topMark]).label ?? "" }}
            marks={() => <MarksList names={allMarks} history={historyByExercise} images={exerciseImages} />} />
        </div>
      )}

      {loading ? (
        // Carga con la firma de marca (el AP latiendo), nunca bloques grises.
        <div className={`flex items-center justify-center py-16 ${compact ? "flex-1" : ""}`}>
          <Spinner size="lg" label="Cargando tu progreso" />
        </div>
      ) : loadError ? (
        <div role="alert" className={fill}>
          <EmptyState
            icon={WifiOff}
            title="No hemos podido cargar tu progreso"
            description="Revisa tu conexión y vuelve a intentarlo. Tus entrenos siguen guardados."
            className={compact ? "flex-1" : undefined}
            action={
              <Button
                type="button"
                variant="secondary"
                size="lg"
                onClick={() => {
                  void hapticTap();
                  setReload((value) => value + 1);
                }}
              >
                Reintentar
              </Button>
            }
          />
        </div>
      ) : exercises.length === 0 ? (
        // Sin entrenos: misma portada que Físico y Récords, con foto real y el camino a Entrenar.
        <ProgressHero
          eyebrow="Tu fuerza"
          title="Tu progreso empieza con tu primer entreno"
          message="Marca tus series al entrenar y aquí verás tus kilos, tu racha y tus récords."
          action={onGoTrain ? { label: "Empezar a entrenar", onClick: onGoTrain } : undefined}
        />
      ) : null}
    </div>
  );
};

type Metric = "volumeKg" | "reps" | "bestEstimated1RmKg";

/** Todas tus marcas; al tocar una, su evolución en la misma hoja (como Récords en la app). */
const MarksList = ({ names, history, images }: { names: string[]; history: Record<string, ExerciseHistoryEntry[]>; images: Record<string, string | undefined> }) => {
  const [open, setOpen] = useState<string | null>(null);
  const [metric, setMetric] = useState<Metric>("bestEstimated1RmKg");
  if (open && history[open]) {
    const list = history[open];
    return (
      <div>
        <button type="button" onClick={() => { void hapticSelection(); setOpen(null); }}
          className="-ml-1 flex min-h-11 items-center gap-1 type-subhead font-semibold text-muted-foreground transition-opacity active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
          <ChevronLeft className="h-5 w-5" aria-hidden="true" /> Todas las marcas
        </button>
        <div className="mt-1 flex items-center gap-4">
          <ExerciseThumb image={images[open]} name={open} size="lg" />
          <span className="min-w-0 flex-1">
            <span className="block type-title3">{open}</span>
            <span className="mt-0.5 block type-subhead tabular-nums text-muted-foreground">Mejor marca · {exerciseRecord(list).label}</span>
          </span>
        </div>
        <div className="surface-card mt-4 p-[18px]">
          <ExerciseProgressChart exerciseName={open} history={list} metric={metric} onMetricChange={setMetric} />
        </div>
        <h3 className="mb-2.5 mt-5 type-title3">Sesiones</h3>
        <ul className="surface-card px-4">
          {[...list].sort((a, b) => b.date.localeCompare(a.date)).map((entry) => (
            <li key={entry.date} className="flex min-h-12 items-center justify-between gap-3 [&+li]:sep-t">
              <span className="type-subhead text-muted-foreground">{entry.sessionLabel}</span>
              <span className="type-headline tabular-nums">{entry.bestSetLabel ?? `${entry.topReps ?? entry.reps} reps`}</span>
            </li>
          ))}
        </ul>
      </div>
    );
  }
  return (
    <ul>
      {names.map((exercise): ReactNode => {
        const best = exerciseRecord(history[exercise]);
        return (
          <li key={exercise} className="[&+li]:sep-t">
            <button type="button"
              onClick={() => { void hapticSelection(); setMetric(best.gainKg !== null || bestOf(history[exercise]) > 0 ? "bestEstimated1RmKg" : "reps"); setOpen(exercise); }}
              className="flex min-h-[72px] w-full items-center gap-3 text-left transition-opacity duration-150 active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
              <ExerciseThumb image={images[exercise]} name={exercise} size="sm" />
              <span className="min-w-0 flex-1">
                <span className="line-clamp-2 block type-headline">{exercise}</span>
                <span className="block type-footnote text-muted-foreground">{sessionsText(history[exercise].length)}{best.gainKg ? ` · +${kgText(best.gainKg)} kg` : ""}</span>
              </span>
              <span className="shrink-0 type-headline tabular-nums">{best.label}</span>
              <ChevronRight className="h-4 w-4 shrink-0 text-muted-foreground/70" strokeWidth={2.5} aria-hidden="true" />
            </button>
          </li>
        );
      })}
    </ul>
  );
};

export default WorkoutProgress;
