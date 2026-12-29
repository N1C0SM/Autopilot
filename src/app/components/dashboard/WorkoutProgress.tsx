import { useExerciseImages } from "@/shared/hooks/useExerciseImages";
import { useExerciseIdentity } from "@/shared/hooks/useExerciseIdentity";
import { currentExerciseName } from "@/shared/lib/exerciseIdentity";
import { useEffect, useMemo, useRef, useState } from "react";
import { ChevronRight, ChevronsUpDown, WifiOff } from "lucide-react";
import { VolumeCard } from "@/app/components/progress/VolumeCard";
import { ProgressHero } from "@/app/components/progress/ProgressHero";
import { ExerciseThumb } from "@/app/components/ExerciseMedia";
import { Button } from "@/shared/components/ui/button";
import { EmptyState } from "@/shared/components/ui/empty-state";
import { Spinner } from "@/shared/components/ui/spinner";
import { hapticSelection, hapticTap } from "@/shared/lib/native";
import { supabase } from "@/shared/integrations/supabase/client";
import { buildExerciseHistory, buildTrainingOverview, exerciseRecord, type ExerciseHistoryEntry, type WorkoutLogRecord } from "@/shared/lib/workoutMetrics";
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

/** El ejercicio con más sesiones (así la gráfica arranca con línea real). */
const mostTrackedOf = (history: Record<string, ExerciseHistoryEntry[]>) =>
  Object.entries(history).sort((a, b) =>
    b[1].length - a[1].length ||
    (b[1][b[1].length - 1]?.date || "").localeCompare(a[1][a[1].length - 1]?.date || ""),
  )[0]?.[0] || "";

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
  const [selectedExercise, setSelectedExercise] = useState(() => (cachedRows ? mostTrackedOf(buildExerciseHistory(cachedRows)) : ""));
  const [metric, setMetric] = useState<"volumeKg" | "reps" | "bestEstimated1RmKg">("volumeKg");
  const [loading, setLoading] = useState(cachedRows === null);
  const [loadError, setLoadError] = useState(false);
  const [reload, setReload] = useState(0);
  const [weekRequest, setWeekRequest] = useState(0);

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

  // Si el ejercicio elegido desaparece de los datos (o cambia de nombre), no se queda uno que ya no
  // existe: se cae al de más sesiones (así la gráfica arranca con línea real).
  useEffect(() => {
    setSelectedExercise((current) => current in historyByExercise ? current : mostTrackedOf(historyByExercise));
  }, [historyByExercise]);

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
  const history = historyByExercise[selectedExercise] || [];
  const overview = useMemo(() => buildTrainingOverview(historyByExercise), [historyByExercise]);
  // Respeta siempre la métrica elegida: sin series con peso, la gráfica explica por qué no hay volumen.
  const selectedMetric = metric;
  const fill = compact ? "flex flex-1 flex-col" : undefined;

  // Las marcas (sin kilos, las repeticiones), los ejercicios con más historial primero.
  const allMarks = exercises.filter((exercise) => exerciseRecord(historyByExercise[exercise]).label);
  // La mejor de todas, por 1RM estimado: la del widget.
  const topMark = [...allMarks].sort((a, b) => bestOf(historyByExercise[b]) - bestOf(historyByExercise[a]) || topRepsOf(historyByExercise[b]) - topRepsOf(historyByExercise[a]))[0];
  const pickExercise = (exercise: string) => {
    void hapticSelection();
    setSelectedExercise(exercise);
  };

  return (
    <div
      role="region"
      aria-label="Progresión por ejercicio"
      className={compact ? "flex min-h-0 flex-1 flex-col overflow-y-auto overscroll-contain" : "flex flex-col"}
    >
      {!loading && !loadError && exercises.length > 0 && (
        // Tu cuerpo por niveles, los dos widgets (marcas y logros), el volumen y la gráfica de cada ejercicio.
        <div className="flex shrink-0 flex-col gap-3 pb-3">
          <HabitProgressSection userId={userId} history={historyByExercise} weekRequest={weekRequest}
            mark={topMark && { name: topMark, image: exerciseImages[topMark], text: exerciseRecord(historyByExercise[topMark]).label ?? "" }}
            marks={(close) => (
            <ul>
              {allMarks.map((exercise) => {
                const best = exerciseRecord(historyByExercise[exercise]);
                return (
                  <li key={exercise} className="sep-t">
                    <button type="button" aria-pressed={exercise === selectedExercise}
                      onClick={() => { pickExercise(exercise); close(); document.getElementById("exercise-detail")?.scrollIntoView({ block: "start", behavior: "smooth" }); }}
                      className="flex min-h-[64px] w-full items-center gap-3 text-left transition-opacity duration-150 active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
                      <ExerciseThumb image={exerciseImages[exercise]} name={exercise} size="sm" />
                      <span className="min-w-0 flex-1">
                        <span className="block truncate type-callout font-semibold">{exercise}</span>
                        <span className="block type-footnote text-muted-foreground">{sessionsText(historyByExercise[exercise].length)}</span>
                      </span>
                      <span className="shrink-0 text-right tabular-nums">
                        <span className="block type-callout font-semibold">{best.label}</span>
                        <span className="block type-footnote text-muted-foreground">{best.gainKg ? `+${kgText(best.gainKg)} kg` : "Sin cambios"}</span>
                      </span>
                    </button>
                  </li>
                );
              })}
            </ul>
            )} />
          <VolumeCard weeks={overview.weeks} onClick={() => setWeekRequest((n) => n + 1)} />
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
      ) : (
        <>
          {/* Un ejercicio y su evolución. Su mejor marca ya está arriba, en «Mejores marcas»: aquí no se repite. */}
          {/* Rediseño 12-2026: sin tarjeta, entre filos (como Fuerza en la app nativa). */}
          <div id="exercise-detail" className="surface-card shrink-0 scroll-mt-4 p-[18px]">
            <div className="relative flex items-center gap-3 rounded-card transition-opacity duration-150 active:opacity-70 has-[:focus-visible]:ring-2 has-[:focus-visible]:ring-ring">
              <ExerciseThumb image={exerciseImages[selectedExercise]} name={selectedExercise} size="sm" />
              <span className="line-clamp-2 min-w-0 flex-1 type-headline">{selectedExercise}</span>
              <ChevronsUpDown className="h-5 w-5 shrink-0 text-muted-foreground" strokeWidth={1.5} aria-hidden="true" />
              <select
                aria-label="Cambiar de ejercicio"
                value={selectedExercise}
                onChange={(event) => pickExercise(event.target.value)}
                className="absolute inset-0 h-full w-full cursor-pointer appearance-none opacity-0 type-body focus-visible:outline-none"
              >
                {exercises.map((exercise) => <option key={exercise} value={exercise}>{exercise} · {sessionsText(historyByExercise[exercise].length)}</option>)}
              </select>
            </div>
            <div className="mt-4">
              <ExerciseProgressChart
                exerciseName={selectedExercise}
                history={history}
                metric={selectedMetric}
                onMetricChange={setMetric}
              />
            </div>
          </div>
        </>
      )}
    </div>
  );
};

export default WorkoutProgress;
