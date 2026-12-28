import { useExerciseImages } from "@/shared/hooks/useExerciseImages";
import { useExerciseIdentity } from "@/shared/hooks/useExerciseIdentity";
import { currentExerciseName } from "@/shared/lib/exerciseIdentity";
import { useEffect, useMemo, useRef, useState } from "react";
import { ArrowUp, ChevronRight, ChevronsUpDown, Flame, TrendingUp, Trophy, WifiOff } from "lucide-react";
import { BRAND_PHOTOS, useBrandPhotos } from "@/shared/lib/brandPhotos";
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
import { StreakSummary } from "@/app/components/habit/StreakSummary";
import ExerciseProgressChart from "@/app/components/dashboard/ExerciseProgressChart";

interface Props {
  userId: string;
  compact?: boolean;
  /** «Empezar a entrenar» desde la portada sin entrenos (como `onNavigate(.train)` en la app). */
  onGoTrain?: () => void;
}

/** Lo que tendrá Fuerza: todo real (gráfica por ejercicio, racha semanal y récords). */
const STRENGTH_PERKS = [
  { icon: TrendingUp, text: "Tu fuerza en cada ejercicio" },
  { icon: Flame, text: "Tu racha de semanas entrenando" },
  { icon: Trophy, text: "Tus récords personales" },
];

/**
 * Subida de la mejor serie desde la primera sesión, en dorado (como las mejoras del resumen del
 * entreno); nada si no ha subido. Es `gainChip` en la app.
 */
const GainChip = ({ kg }: { kg: number | null }) =>
  kg ? (
    <span aria-label={`+${kgText(kg)} kg desde tu primera sesión`} className="inline-flex shrink-0 items-center gap-1 whitespace-nowrap type-footnote font-semibold tabular-nums text-primary">
      <ArrowUp className="h-3.5 w-3.5" strokeWidth={2.5} aria-hidden />+{kgText(kg)} kg
    </span>
  ) : null;

/** Caché de pantalla de Fuerza: al volver se pinta lo último visto y la red refresca por detrás (como la app). */
const STRENGTH_CACHE = "progress-strength";

/** El ejercicio con más sesiones (así la gráfica arranca con línea real). */
const mostTrackedOf = (history: Record<string, ExerciseHistoryEntry[]>) =>
  Object.entries(history).sort((a, b) =>
    b[1].length - a[1].length ||
    (b[1][b[1].length - 1]?.date || "").localeCompare(a[1][a[1].length - 1]?.date || ""),
  )[0]?.[0] || "";

/** «1 sesión» / «12 sesiones». */
const sessionsText = (n: number) => `${n} ${n === 1 ? "sesión" : "sesiones"}`;

const WorkoutProgress = ({ userId, compact = false, onGoTrain }: Props) => {
  useBrandPhotos(); // repinta las fotos de marca cuando llega su URL actual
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
  const [showAll, setShowAll] = useState(false);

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
  // Los mismos días que cuenta la racha de Hoy: el historial más las sesiones marcadas.
  const streakDays = useMemo(() => new Set([
    ...(readScreen<string[]>(userId, HABIT_DAYS_CACHE) ?? []),
    ...Object.values(historyByExercise).flat().map((entry) => entry.date.slice(0, 10)),
  ]), [userId, historyByExercise]);
  const latest = history[history.length - 1];
  // Respeta siempre la métrica elegida: sin series con peso, la gráfica explica por qué no hay volumen.
  const selectedMetric = metric;
  // 1RM estimado del ejercicio: su mejor marca de siempre (solo series con peso).
  const oneRms = history.map((entry) => entry.bestEstimated1RmKg).filter((v): v is number => v !== null);
  const best1Rm = oneRms.length ? Math.max(...oneRms) : null;
  const fill = compact ? "flex flex-1 flex-col" : undefined;

  const record = exerciseRecord(history);
  // Las demás filas: los ejercicios con más historial primero (ya vienen así); 3 a la vista y el resto con «Ver todos».
  const others = exercises.filter((exercise) => exercise !== selectedExercise);
  const visibleOthers = showAll ? others : others.slice(0, 3);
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
        // Primero la racha con su calendario, como el Resumen de la app; debajo, la fuerza.
        <>
          <section aria-label="Tu racha" className="surface-card shrink-0 rounded-sheet p-5"><StreakSummary days={streakDays} /></section>
          <h3 className="mb-2.5 mt-8 shrink-0 type-section">Tu fuerza</h3>
        </>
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
          photo={BRAND_PHOTOS.pullupBar}
          photoPosition="50% 30%"
          eyebrow="Tu fuerza"
          title="Tu progreso empieza con tu primer entreno"
          message="Marca tus series al entrenar y aquí verás tus kilos, tu racha y tus récords."
          perks={STRENGTH_PERKS}
          action={onGoTrain ? { label: "Empezar a entrenar", onClick: onGoTrain } : undefined}
        />
      ) : (
        <>
          {/* Ejercicio principal: foto (o su huella), mejor marca (la serie de más 1RM) y su subida, con la gráfica en la misma tarjeta. */}
          {/* Rediseño 12-2026: sin tarjeta, entre filos (como Fuerza en la app nativa). */}
          <div className={compact ? "surface-card flex flex-1 flex-col p-4" : "surface-card p-4"}>
            <div className="relative flex items-start gap-3.5 rounded-card transition-opacity duration-150 active:opacity-70 has-[:focus-visible]:ring-2 has-[:focus-visible]:ring-ring">
              <ExerciseThumb image={exerciseImages[selectedExercise]} name={selectedExercise} size="lg" />
              <span className="min-w-0 flex-1">
                <span className="flex items-start gap-2">
                  <span className="line-clamp-2 min-w-0 flex-1 type-figure text-[21px]">{selectedExercise}</span>
                  <ChevronsUpDown className="mt-0.5 h-5 w-5 shrink-0 text-muted-foreground" strokeWidth={1.5} aria-hidden="true" />
                </span>
                {record.label ? (
                  <>
                    <span className="mt-1 block type-kicker text-muted-foreground">Mejor marca</span>
                    {/* La cifra en cifra redondeada y nunca partida; la subida baja entera si no cabe. */}
                    <span className="mt-1 flex flex-wrap items-center gap-x-2.5 gap-y-1.5">
                      <span className="whitespace-nowrap type-figure text-[27px] leading-none">{record.label}</span>
                      <GainChip kg={record.gainKg} />
                    </span>
                  </>
                ) : (
                  // Sin peso no hay marca que enseñar: se dice cuántas sesiones lleva, sin guiones.
                  <span className="mt-1 block type-subhead tabular-nums text-muted-foreground">
                    {history.length} {history.length === 1 ? "sesión registrada" : "sesiones registradas"}
                  </span>
                )}
              </span>
              <select
                aria-label="Cambiar de ejercicio"
                value={selectedExercise}
                onChange={(event) => pickExercise(event.target.value)}
                className="absolute inset-0 h-full w-full cursor-pointer appearance-none opacity-0 type-body focus-visible:outline-none"
              >
                {exercises.map((exercise) => <option key={exercise} value={exercise}>{exercise} · {sessionsText(historyByExercise[exercise].length)}</option>)}
              </select>
            </div>
            <div className={compact ? "mt-4 flex flex-1 flex-col" : "mt-4"}>
              <ExerciseProgressChart
                compact={compact}
                exerciseName={selectedExercise}
                history={history}
                metric={selectedMetric}
                onMetricChange={setMetric}
              />
            </div>
            {/* 1RM estimado (la mejor marca de siempre) y la última sesión, como `statsRow` en la app. */}
            {best1Rm !== null && latest && (
              <div className="mt-4 grid shrink-0 grid-cols-2 pt-3 sep-t">
                <div className="min-w-0 pr-3">
                  <p className="type-kicker text-muted-foreground">1RM estimado</p>
                  <p className="mt-1 whitespace-nowrap type-figure text-[21px] tabular-nums">{kgText(best1Rm)} kg</p>
                </div>
                <div className="min-w-0 pl-3 sep-l">
                  <p className="type-kicker text-muted-foreground">Última sesión</p>
                  <p className="mt-1 whitespace-nowrap type-figure text-[21px] tabular-nums">{latest.sessionLabel}</p>
                </div>
              </div>
            )}
          </div>

          {visibleOthers.length > 0 && (
            <ul aria-label="Otros ejercicios" className="mt-6 border-t border-border">
              {visibleOthers.map((exercise) => {
                const best = exerciseRecord(historyByExercise[exercise]);
                return (
                  <li key={exercise}>
                    <button
                      type="button"
                      onClick={() => pickExercise(exercise)}
                      className="flex min-h-[72px] w-full items-center gap-3.5 border-b border-border py-3 text-left transition-opacity duration-150 active:opacity-70 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
                    >
                      <ExerciseThumb image={exerciseImages[exercise]} name={exercise} size="md" />
                      <span className="min-w-0 flex-1">
                        <span className="block truncate type-headline">{exercise}</span>
                        <span className="mt-0.5 block line-clamp-2 type-footnote tabular-nums text-muted-foreground">
                          {/* La cifra nunca se parte: si no cabe en una línea, baja entera a la segunda. */}
                          {best.label ? <><span className="whitespace-nowrap">Mejor marca</span> <span className="whitespace-nowrap">{best.label}</span></> : `${historyByExercise[exercise].length} ${historyByExercise[exercise].length === 1 ? "sesión" : "sesiones"}`}
                        </span>
                      </span>
                      <GainChip kg={best.gainKg} />
                      <ChevronRight className="h-4 w-4 shrink-0 text-muted-foreground" strokeWidth={2.5} aria-hidden />
                    </button>
                  </li>
                );
              })}
            </ul>
          )}
          {others.length > 3 && (
            // Botón en píldora secundaria: el dorado queda para lo importante.
            <Button
              type="button"
              variant="secondary"
              size="lg"
              aria-expanded={showAll}
              onClick={() => { void hapticTap(); setShowAll((value) => !value); }}
              className="mt-3 w-full shrink-0"
            >
              {showAll ? "Ver menos ejercicios" : "Ver todos mis ejercicios"}
            </Button>
          )}

          <div className="mt-8 flex shrink-0 flex-col gap-4">
            <HabitProgressSection userId={userId} history={historyByExercise} weeks={overview.weeks} />
          </div>
        </>
      )}
    </div>
  );
};

export default WorkoutProgress;
