import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { supabase } from "@/shared/integrations/supabase/client";
import { useExerciseIdentity } from "@/shared/hooks/useExerciseIdentity";
import { currentExerciseName, exerciseGroupKey } from "@/shared/lib/exerciseIdentity";
import { CalendarDays, ChevronLeft, Dumbbell, Sparkles, Trophy, WifiOff } from "lucide-react";
import { EmptyState } from "@/shared/components/ui/empty-state";
import { Button } from "@/shared/components/ui/button";
import { ListGroup, ListRow } from "@/shared/components/ui/list";
import { Tabs, TabsList, TabsTrigger } from "@/shared/components/ui/tabs";
import { Spinner } from "@/shared/components/ui/spinner";
import { Skeleton } from "@/shared/components/ui/skeleton";
import { hapticSelection, hapticTap } from "@/shared/lib/native";
import { kgText } from "@/shared/lib/workoutSummaryFormat";
import { BRAND_PHOTOS, useBrandPhotos } from "@/shared/lib/brandPhotos";
import { ProgressHero } from "@/app/components/progress/ProgressHero";
import { useExerciseImages } from "@/shared/hooks/useExerciseImages";
import { fastImage, THUMB_SIDE } from "@/shared/lib/fastImage";
import { isArtwork } from "@/shared/lib/exerciseArtwork";
import { readScreen, writeScreen } from "@/shared/lib/screenCache";
import { buildExerciseHistory, type WorkoutLogRecord } from "@/shared/lib/workoutMetrics";
import ExerciseProgressChart from "@/app/components/dashboard/ExerciseProgressChart";

interface PR {
  id: string;
  exercise_name: string;
  /** Id de la biblioteca cuando la fila lo guarda: resuelve el nombre actual tras un renombre. */
  exercise_id?: string | null;
  weight: number;
  reps: number;
  estimated_1rm: number | null;
  achieved_at: string;
}

interface Props {
  userId: string;
  /** «Ir a entrenar» desde la portada sin récords (como `onNavigate(.train)` en la app). */
  onGoTrain?: () => void;
}

/** Lo que guarda Récords: la mejor marca de cada ejercicio, los nuevos del mes y su fecha. */
const RECORD_PERKS = [
  { icon: Trophy, text: "Tu mejor marca de cada ejercicio" },
  { icon: Sparkles, text: "Los récords nuevos de cada mes" },
  { icon: CalendarDays, text: "El día en que rompiste cada uno" },
];

/** Caché de pantalla de Récords: al volver se pintan al instante y la red refresca por detrás (como la app). */
const RECORDS_CACHE = "progress-records";

/** «2026-11» de una fecha ISO o «YYYY-MM-DD», en hora local. */
const toMonthKey = (date: string) => {
  const d = new Date(date);
  return Number.isNaN(d.getTime()) ? "" : `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}`;
};

const PRsList = ({ userId, onGoTrain }: Props) => {
  useBrandPhotos(); // repinta las fotos de marca cuando llega su URL actual
  // La biblioteca manda: los nombres guardados en los récords se resuelven a su ficha actual.
  const identity = useExerciseIdentity();
  const [cached] = useState(() => readScreen<PR[]>(userId, RECORDS_CACHE));
  const painted = useRef(cached !== null);
  const [rows, setRows] = useState<PR[]>(() => cached ?? []);
  const [loading, setLoading] = useState(cached === null);
  const [loadError, setLoadError] = useState(false);
  const [reload, setReload] = useState(0);
  const [selectedName, setSelectedName] = useState<string | null>(null);
  const [detailLogs, setDetailLogs] = useState<WorkoutLogRecord[] | null>(null);
  const [detailError, setDetailError] = useState(false);
  const [detailReload, setDetailReload] = useState(0);
  const [metric, setMetric] = useState<"bestEstimated1RmKg" | "volumeKg" | "reps">("bestEstimated1RmKg");
  const [recordRange, setRecordRange] = useState<"8S" | "12S" | "6M" | "1A" | "Todo">("8S");

  // Mejor 1RM por ejercicio con su nombre actual: el historial viejo y el nuevo no se parten en dos.
  const prs = useMemo(() => {
    const best: Record<string, PR> = {};
    for (const row of rows) {
      const key = exerciseGroupKey(identity, row);
      const pr = { ...row, exercise_name: currentExerciseName(identity, row) };
      if (!best[key] || (pr.estimated_1rm ?? 0) > (best[key].estimated_1rm ?? 0)) best[key] = pr;
    }
    return Object.values(best).sort((a, b) => (b.estimated_1rm ?? 0) - (a.estimated_1rm ?? 0));
  }, [rows, identity]);

  const images = useExerciseImages(prs.slice(0, 20).map((pr) => pr.exercise_name));

  useEffect(() => {
    if (!selectedName) return;
    let cancelled = false;
    setDetailLogs(null);
    setDetailError(false);
    void supabase
      .from("workout_logs")
      .select("exercise_name, exercise_id, logged_at, sets_completed")
      .eq("user_id", userId)
      .order("logged_at", { ascending: false })
      .limit(500)
      .then(({ data, error }) => {
        if (cancelled) return;
        if (error || !data) {
          setDetailError(true);
          return;
        }
        setDetailLogs(data as WorkoutLogRecord[]);
      });
    return () => { cancelled = true; };
  }, [selectedName, userId, detailReload]);

  const selectedHistory = useMemo(() => {
    if (!selectedName || !detailLogs) return [];
    const logs = detailLogs.map((log) => ({
      ...log,
      exercise_name: currentExerciseName(identity, log),
    }));
    return buildExerciseHistory(logs)[selectedName] ?? [];
  }, [detailLogs, identity, selectedName]);

  const retry = useCallback(() => {
    void hapticTap();
    setReload((value) => value + 1);
  }, []);

  useEffect(() => {
    let cancelled = false;
    const load = async () => {
      // Con récords ya pintados, la red refresca por detrás sin volver al AP.
      if (!painted.current) setLoading(true);
      setLoadError(false);
      const { data, error } = await supabase
        .from("personal_records")
        .select("*")
        .eq("user_id", userId)
        .order("estimated_1rm", { ascending: false, nullsFirst: false })
        .limit(50);

      if (cancelled) return;
      // Un fallo de red no puede parecer «Sin récords aún»: se muestra error y reintento.
      if (error || !data) {
        // Sin red pero con lo último visto, se queda en pantalla.
        if (!painted.current) setLoadError(true);
        setLoading(false);
        return;
      }
      // Se guardan las filas tal cual: agrupar y poner al día los nombres se hace al pintar.
      writeScreen(userId, RECORDS_CACHE, data as PR[]);
      painted.current = true;
      setRows(data as PR[]);
      setLoading(false);
    };
    void load();
    return () => { cancelled = true; };
  }, [userId, reload]);

  const formatDate = (date: string) =>
    new Date(date).toLocaleDateString("es-ES", { day: "numeric", month: "short", year: "numeric" });
  // Decimales en español (49,6), como en el resto de la app.
  const kg = kgText;

  if (loading) {
    // El AP latiendo es la firma de carga — Spinner, nunca bloques grises (ver platformParity.test.ts).
    return (
      <div className="flex justify-center py-16">
        <Spinner size="lg" label="Cargando tus récords" />
      </div>
    );
  }

  if (loadError) {
    return (
      <div role="alert">
        <EmptyState
          icon={WifiOff}
          title="No hemos podido cargar tus récords"
          description="Revisa tu conexión y vuelve a intentarlo. Tus marcas siguen guardadas."
          action={
            <Button type="button" variant="secondary" size="lg" onClick={retry}>
              Reintentar
            </Button>
          }
        />
      </div>
    );
  }

  if (prs.length === 0) {
    return (
      // Sin récords: misma portada que Físico, con foto real, lo que guarda Récords y el camino a Entrenar.
      <ProgressHero
        photo={BRAND_PHOTOS.dumbbells}
        photoPosition="50% 40%"
        eyebrow="Tus récords"
        title="Tu primer récord está a un entreno"
        message="Cada vez que registras una serie con peso, guardamos tu mejor marca de ese ejercicio."
        perks={RECORD_PERKS}
        action={onGoTrain ? { label: "Ir a entrenar", onClick: onGoTrain } : undefined}
      />
    );
  }

  if (selectedName) {
    const pr = prs.find((row) => row.exercise_name === selectedName);
    const history = selectedHistory;
    const rangeDays = ({ "8S": 56, "12S": 84, "6M": 183, "1A": 365, Todo: null } as const)[recordRange];
    const cutoff = rangeDays === null ? null : Date.now() - rangeDays * 24 * 60 * 60 * 1000;
    const rangeHistory = cutoff === null ? history : history.filter((entry) => new Date(`${entry.date}T12:00:00`).getTime() >= cutoff);
    const totalVolume = history.reduce((sum, entry) => sum + entry.volumeKg, 0);
    return (
      <div className="space-y-5">
        <button
          type="button"
          onClick={() => { void hapticTap(); setSelectedName(null); }}
          className="inline-flex min-h-11 items-center gap-2 type-subhead text-muted-foreground transition-colors hover:text-foreground"
          aria-label="Volver a récords personales"
        >
          <ChevronLeft className="h-5 w-5" aria-hidden /> Récords personales
        </button>
        <section className="surface-card flex items-center gap-3 p-4" aria-label={`Récord personal de ${selectedName}`}>
          <span className="flex h-16 w-16 shrink-0 items-center justify-center overflow-hidden rounded-media bg-secondary">
            {images[selectedName]
              ? <img src={fastImage(images[selectedName], THUMB_SIDE)} alt="" className={`h-full w-full ${isArtwork(images[selectedName]) ? "object-contain" : "object-cover object-[50%_30%]"}`} />
              : <Dumbbell className="h-6 w-6 text-muted-foreground" aria-hidden />}
          </span>
          <div className="min-w-0">
            <h2 className="type-title2 truncate">{selectedName}</h2>
            {pr && <p className="mt-1 type-subhead text-muted-foreground">Mejor marca · {kg(pr.weight)} kg × {pr.reps}{pr.estimated_1rm != null ? ` · 1RM ~${kg(pr.estimated_1rm)} kg` : ""}</p>}
          </div>
        </section>
        <section className="surface-card space-y-3 p-4" aria-labelledby="record-evolution-title">
          <h3 id="record-evolution-title" className="type-section">Evolución de fuerza</h3>
          <Tabs value={recordRange} onValueChange={(value) => { void hapticSelection(); setRecordRange(value as typeof recordRange); }}>
            <TabsList aria-label="Rango de evolución" className="flex w-full">
              {(["8S", "12S", "6M", "1A", "Todo"] as const).map((range) => <TabsTrigger key={range} value={range}>{range}</TabsTrigger>)}
            </TabsList>
          </Tabs>
          {detailLogs === null && !detailError ? (
            <div className="flex justify-center py-10"><Spinner label={`Cargando el historial de ${selectedName}`} /></div>
          ) : detailError ? (
            <EmptyState icon={WifiOff} title="No hemos podido cargar la evolución" description="Tu récord sigue guardado. Vuelve a intentarlo." action={<Button type="button" variant="secondary" onClick={() => setDetailReload((value) => value + 1)}>Reintentar</Button>} />
          ) : rangeHistory.length ? (
            <ExerciseProgressChart exerciseName={selectedName} history={rangeHistory} metric={metric} onMetricChange={setMetric} />
          ) : (
            <EmptyState icon={Dumbbell} title="Aún no hay sesiones para comparar" description="Tu récord está guardado. Las sesiones nuevas aparecerán aquí al registrarlas." />
          )}
        </section>
        {detailLogs !== null && history.length > 0 && (
          <div className="grid grid-cols-2 gap-2.5" role="group" aria-label="Resumen del ejercicio">
            <div className="surface-card px-3 py-3.5"><p className="type-kicker text-muted-foreground">Sesiones</p><p className="mt-1 type-figure text-[24px] leading-none">{history.length}</p></div>
            <div className="surface-card px-3 py-3.5"><p className="type-kicker text-muted-foreground">Volumen registrado</p><p className="mt-1 type-figure text-[24px] leading-none">{kg(totalVolume)} kg</p></div>
          </div>
        )}
        <section aria-labelledby="record-history-title">
          <h3 id="record-history-title" className="mb-2.5 type-section">Historial de sesiones</h3>
          {detailLogs === null && !detailError ? <div className="surface-card flex justify-center py-8"><Spinner label="Cargando sesiones" /></div> : history.length ? (
            <ListGroup>
              {[...history].reverse().map((entry) => (
                <ListRow key={entry.date} title={entry.bestSetLabel ?? `${entry.reps} reps · sin peso`} subtitle={`${entry.sessionLabel} · ${entry.loadedSets ? `${kg(entry.volumeKg)} kg de volumen` : "Sesión registrada"}`} trailing={entry.bestEstimated1RmKg == null ? undefined : <span className="whitespace-nowrap type-footnote tabular-nums text-muted-foreground">~{kg(entry.bestEstimated1RmKg)} kg</span>} />
              ))}
            </ListGroup>
          ) : detailError ? <p className="surface-card p-4 type-body text-muted-foreground">No se ha podido cargar el historial.</p> : <EmptyState icon={CalendarDays} title="Sin sesiones recientes" description="Las sesiones de este ejercicio aparecerán aquí al registrarlas." />}
        </section>
      </div>
    );
  }

  const top = prs[0];
  const topHasEstimate = top.estimated_1rm != null;
  // Cifras de cabecera, todas de los propios récords: cuántos, cuántos de este mes y el último.
  const monthKey = toMonthKey(new Date().toISOString());
  const isThisMonth = (pr: PR) => toMonthKey(pr.achieved_at) === monthKey;
  const thisMonth = prs.filter(isThisMonth).length;
  const latest = prs.reduce((a, b) => (a.achieved_at > b.achieved_at ? a : b));
  const shortDate = (date: string) => new Date(date).toLocaleDateString("es-ES", { day: "numeric", month: "short" });

  const topImage = images[top.exercise_name];

  return (
    // Una columna (también en la web ancha y el Mac, dentro de la columna de 680), como la app.
    <div className="space-y-6">
      <section aria-label="Tu mejor marca" className="relative overflow-hidden rounded-sheet bg-card">
        {/* Portada del récord con la foto real del ejercicio; sin foto, la tarjeta compacta con la cifra. */}
        {topImage && <>
          {/* Imágenes sin fondo: la figura entera a la derecha con un halo dorado, no recortada a sangre. */}
          <span aria-hidden="true" className="absolute inset-0 bg-[radial-gradient(circle_at_75%_45%,hsl(var(--primary)/0.18),transparent_60%)]" />
          <img src={topImage} alt="" decoding="async" className="absolute inset-y-3 right-2 h-[calc(100%-1.5rem)] w-3/5 object-contain object-right animate-in fade-in duration-500" />
          <span aria-hidden="true" className="absolute inset-0 bg-gradient-to-r from-card via-card/40 to-transparent" />
        </>}
        <div className={`relative flex flex-col justify-end p-5 ${topImage ? "min-h-[16rem]" : ""}`}>
          <p className="type-kicker text-white/70">
            Tu mejor marca
          </p>
          <p className={`mt-2 whitespace-nowrap text-foreground`}>
            <span className="type-figure text-[70px] leading-none">{kg(topHasEstimate ? top.estimated_1rm! : top.weight)}</span>
            <span className={`ml-1.5 type-title3 text-muted-foreground`}>kg</span>
          </p>
          <p className={`mt-2 line-clamp-2 type-subhead text-muted-foreground`}>
            {topHasEstimate
              ? `1RM estimado en ${top.exercise_name}`
              : `Tu mejor serie en ${top.exercise_name}, ${top.reps} ${top.reps === 1 ? "rep" : "reps"}`}
          </p>
        </div>
      </section>

      <div className="space-y-6">
      <div className="grid grid-cols-3 gap-2.5" role="group" aria-label="Resumen de tus récords">
        {[
          { value: String(prs.length), label: "Ejercicios con récord", accent: false },
          { value: String(thisMonth), label: "Nuevos este mes", accent: thisMonth > 0 },
          { value: shortDate(latest.achieved_at), label: "Último récord", accent: false },
        ].map((stat) => (
          <div key={stat.label} className="surface-card flex min-w-0 flex-col-reverse items-start gap-1 px-3 py-3.5">
            <p className={`max-w-full truncate type-figure text-[22px] leading-none ${stat.accent ? "text-primary" : ""}`}>{stat.value}</p>
            <p className="type-kicker text-muted-foreground">{stat.label}</p>
          </div>
        ))}
      </div>
      <section aria-labelledby="records-list-title">
      <h3 id="records-list-title" className="mb-2.5 type-section">Tus récords personales</h3>
      <ListGroup>
        {prs.slice(0, 20).map((pr) => (
          <ListRow
            key={pr.id}
            onClick={() => { void hapticTap(); setMetric("bestEstimated1RmKg"); setRecordRange("8S"); setSelectedName(pr.exercise_name); }}
            chevron
            leading={<span aria-hidden="true" className="flex h-11 w-11 items-center justify-center overflow-hidden rounded-media bg-secondary">{images[pr.exercise_name] ? <img src={fastImage(images[pr.exercise_name], THUMB_SIDE)} alt="" loading="lazy" decoding="async" className={`h-full w-full ${isArtwork(images[pr.exercise_name]) ? "object-contain" : "object-cover object-[50%_30%]"}`} /> : <Dumbbell className="h-[18px] w-[18px] text-muted-foreground" strokeWidth={1.75} />}</span>}
            title={pr.exercise_name}
            subtitle={isThisMonth(pr)
              ? <span className="inline-flex items-center gap-1.5">{formatDate(pr.achieved_at)}<span className="type-kicker text-primary">Nuevo</span></span>
              : formatDate(pr.achieved_at)}
            trailing={
              // Las cifras nunca se parten: «80 kg × 5» y «1RM ~93 kg» van enteras en su línea.
              <span className="block text-right">
                <span className="block whitespace-nowrap type-body font-semibold tabular-nums">
                  {kg(pr.weight)} kg × {pr.reps}
                </span>
                {pr.estimated_1rm != null && (
                  <span className="mt-0.5 block whitespace-nowrap type-footnote tabular-nums text-muted-foreground">
                    1RM ~{kg(pr.estimated_1rm)} kg
                  </span>
                )}
              </span>
            }
          />
        ))}
      </ListGroup>
      </section>
      </div>
    </div>
  );
};

export default PRsList;
