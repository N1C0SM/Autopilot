import { removeExerciseFromDrive, syncLibraryToDrive, ensureFolderPath, exerciseFolderPath, listExerciseFolders, listExerciseImages, publishDriveFile, uploadExerciseFile, isAnimatedImage, type DriveExerciseFile, type DriveFolderOption } from "@/shared/lib/exerciseDrive";
import { errorMessage, functionErrorMessage } from "@/shared/lib/runtimeValues";
import { getExerciseTrackingConfig, TRACKING_MODES } from "@/shared/lib/exerciseTrackingConfig";
import { useState, useEffect, useMemo, useRef, useCallback, type ReactNode } from "react";
import { supabase } from "@/shared/integrations/supabase/client";
import { Button } from "@/shared/components/ui/button";
import { Input } from "@/shared/components/ui/input";
import { Switch } from "@/shared/components/ui/switch";
import { Progress } from "@/shared/components/ui/progress";
import { ListGroup, ListRow } from "@/shared/components/ui/list";
import { EmptyState } from "@/shared/components/ui/empty-state";
import { Spinner } from "@/shared/components/ui/spinner";
import { Dialog, DialogContent, DialogHeader, DialogTitle } from "@/shared/components/ui/dialog";
import {
  AlertDialog,
  AlertDialogAction,
  AlertDialogCancel,
  AlertDialogContent,
  AlertDialogDescription,
  AlertDialogFooter,
  AlertDialogHeader,
  AlertDialogTitle,
} from "@/shared/components/ui/alert-dialog";
import { toast } from "sonner";
import {
  Check, ChevronRight, Dumbbell, Play, Search, X, Trash2, CheckSquare, Square,
} from "lucide-react";
import type { Exercise } from "@/shared/types/training";
import {
  EXERCISE_TYPES, LEVELS,
  PRIORITIES, STIMULUS_TYPES, LOAD_LEVELS, FATIGUE_LEVELS, RECOMMENDED_ORDERS, SKILL_TAGS,
} from "@/shared/types/training";
import ExerciseMedia from "@/app/components/ExerciseMedia";
import { ExercisePreviewSheet, type ExercisePreviewData } from "@/app/components/ExercisePreviewSheet";
import { useExerciseImage, pickExerciseImage, useLightMedia } from "@/shared/lib/exerciseLightMedia";
import { hapticSelection, hapticTap } from "@/shared/lib/native";
import { cn } from "@/shared/lib/utils";
import { skipAutoFocusOnTouch } from "@/app/components/admin-library/touchAutoFocus";
import { WithImageFallback } from "@/app/components/admin-library/WithImageFallback";
import { AdminExerciseThumb } from "@/app/components/admin-library/AdminExerciseThumb";
import GymVisualImport from "@/app/components/admin-library/GymVisualImport";
import ThemeFolderImport from "@/app/components/admin-library/ThemeFolderImport";
import CatalogImport from "@/app/components/admin-library/CatalogImport";
import PlanVideos from "@/app/components/admin-library/PlanVideos";
import ClipUpload from "@/app/components/admin-library/ClipUpload";
import { fetchAllRows } from "@/shared/lib/fetchAllRows";
import { withExerciseAlias } from "@/shared/lib/exerciseIdentity";
import { reloadExerciseIdentity } from "@/shared/hooks/useExerciseIdentity";
import { ExerciseMediaOptions } from "@/app/components/admin-library/ExerciseMediaOptions";
import { MuscleGroupsEditor } from "@/app/components/admin-library/MuscleGroupsEditor";
import { useMuscleGroups } from "@/shared/lib/muscleGroups";

/**
 * Versión del estilo visual actual. Debe coincidir con MEDIA_STYLE_VERSION de la
 * edge function`exercise-video`; los medios con otra versión (o sin versión) se
 * marcan como"estilo antiguo" y se pueden regenerar.
 */
const MEDIA_STYLE_VERSION = 4;

/** Un vídeo con IA tarda 1–3 minutos; damos 10 de margen. */
const VIDEO_DEADLINE_MS = 10 * 60 * 1000;

/** Columnas de medios que la biblioteca necesita además del tipo Exercise. */
type ExerciseRow = Exercise & {
  media_style_version?: number | null;
  image_generated_at?: string | null;
  video_generated_at?: string | null;
  media_error?: string | null;
  /** 1 = vídeo clave: la cola de pendientes lo genera primero. */
  video_priority?: number | null;
  /** draft/pending solo se ven en el admin; published/archived, en la app del usuario. */
  status?: string | null;
};

/** El estado de un ejercicio, como lo lee la app: los del admin sin publicar se marcan en la fila. */
const STATUS_LABELS: Record<string, string> = {
  draft: "Borrador",
  pending: "Pendiente",
  published: "Publicado",
  archived: "Archivado",
};


const isOldStyle = (exercise: ExerciseRow) => (exercise.media_style_version ?? 0) !== MEDIA_STYLE_VERSION;
/** Tiene algún medio pero generado con un estilo anterior (o sin versión). */
const hasOutdatedMedia = (exercise: ExerciseRow) =>
  Boolean(exercise.image_url || exercise.video_url) && isOldStyle(exercise);
const needsGeneration = (exercise: ExerciseRow) =>
  !exercise.image_url || !exercise.video_url || hasOutdatedMedia(exercise);

/**
 * Ruta del objeto dentro del bucket público site-assets a partir de su URL
 * pública. Devuelve null para URLs externas (YouTube, etc.) o ajenas al prefijo.
 */
const siteAssetPath = (url: string | null | undefined, prefix: string): string | null => {
  if (!url) return null;
  const marker ="/site-assets/";
  const index = url.indexOf(marker);
  if (index === -1) return null;
  const path = url.slice(index + marker.length).split("?")[0];
  return path.startsWith(prefix) ? path : null;
};

/* ── Helpers ── */

const SELECT_CLASS =
  "field w-full text-foreground focus-visible:outline-none md:focus-visible:ring-2 md:focus-visible:ring-primary/40";

const SmallSelect = ({ value, onChange, options, placeholder }: {
  value: string; onChange: (v: string) => void;
  options: readonly string[]; placeholder?: string;
}) => (
  <select
    className={SELECT_CLASS}
    value={value}
    onChange={(e) => { void hapticSelection(); onChange(e.target.value); }}
  >
    <option value="">{placeholder || "—"}</option>
    {options.map((o) => <option key={o} value={o}>{o}</option>)}
  </select>
);

const NumSelect = ({ value, onChange, options }: {
  value: number | null | undefined; onChange: (v: number) => void;
  options: readonly { value: number; label: string }[];
}) => (
  <select
    className={SELECT_CLASS}
    value={value ?? ""}
    onChange={(e) => { void hapticSelection(); onChange(parseInt(e.target.value) || 1); }}
  >
    {options.map((o) => <option key={o.value} value={o.value}>{o.label}</option>)}
  </select>
);

/** Campo suelto con su etiqueta encima. */
const FormField = ({ label, children, className }: { label: string; children: ReactNode; className?: string }) => (
  <label className={cn("block min-w-0", className)}>
    <span className="mb-1.5 block type-subhead text-muted-foreground">{label}</span>
    {children}
  </label>
);

/** Sección de la hoja: cabecera de grupo y contenido apilado. */
const FormSection = ({ title, children }: { title: string; children: ReactNode }) => (
  <section>
    <h3 className="type-group-header px-4 pb-1.5">{title}</h3>
    <div className="space-y-3">{children}</div>
  </section>
);

const Hint = ({ children }: { children: ReactNode }) => (
  <p className="type-footnote text-muted-foreground">{children}</p>
);

const TRACKING_LABELS: Record<string, string> = {
  weighted_reps: "KG + Repes",
  bodyweight_reps: "Peso corporal (PC)",
  weighted_bodyweight: "Lastre + Repes",
  seconds_only: "Segundos",
  assisted_reps: "Asistida + Repes",
};

const CRITERIA = [
  { key: "is_stable" as const, label: "Estable", hint: "Permite ejecución sin que el equilibrio limite la carga" },
  { key: "is_progressable" as const, label: "Progresable", hint: "Se puede aumentar carga/reps sesión a sesión" },
  { key: "high_tension" as const, label: "Alta tensión", hint: "Genera mucha tensión en el músculo objetivo" },
];

/** «A», «A y B», «A, B y C»: los criterios en una frase. */
const listInSpanish = (items: readonly string[]) =>
  items.length < 2 ? (items[0] ?? "") : `${items.slice(0, -1).join(", ")} y ${items[items.length - 1]}`;

/* ── Fila de la biblioteca ── */

/** Clasificación de un ejercicio, para el subtítulo de su fila: solo grupo muscular y tipo. */
const ExerciseMeta = ({ exercise: ex }: { exercise: ExerciseRow }) => {
  const categories = [ex.muscle_group, ex.exercise_type].filter((c): c is string => Boolean(c));
  return (
    <span className="mt-1 flex flex-wrap items-center gap-x-2 gap-y-1">
      {categories.map((category) => (
        <span key={category} className="rounded-full bg-secondary px-2 py-0.5 text-muted-foreground">
          {category}
        </span>
      ))}
      {categories.length === 0 && <span>Sin clasificar</span>}
      {/* Lo que no está publicado no sale en la app del usuario: se marca aquí. */}
      {ex.status && ex.status !== "published" && (
        <span className="rounded-full bg-primary/15 px-2 py-0.5 font-semibold text-primary">
          {STATUS_LABELS[ex.status] ?? ex.status}
        </span>
      )}
    </span>
  );
};

/* ── Exercise Form Dialog ── */

const ExerciseFormDialog = ({
  open, onOpenChange, initial, onSave, onDelete, loading, allExercises, onMediaChange, muscleGroups,
}: {
  open: boolean;
  onOpenChange: (v: boolean) => void;
  initial?: Exercise | null;
  onSave: (data: Partial<Exercise>) => void;
  onDelete?: (exercise: Exercise) => void;
  loading: boolean;
  allExercises: Exercise[];
  onMediaChange?: () => void;
  /** Catálogo editable de Admin → Grupos musculares (`muscle_groups`). */
  muscleGroups: readonly string[];
}) => {
  const [form, setForm] = useState<Partial<Exercise>>({});
  const [altSearch, setAltSearch] = useState("");
  const [aiLoading, setAiLoading] = useState(false);
  const [imgUploading, setImgUploading] = useState(false);
  const [imgAiLoading, setImgAiLoading] = useState(false);
  const [genLoading, setGenLoading] = useState(false);
  const [genStatus, setGenStatus] = useState<string | null>(null);
  const [statusBusy, setStatusBusy] = useState(false);
  const imageInputRef = useRef<HTMLInputElement>(null);

  // Lo que el usuario verá en la ficha: el medio administrado manda y `image_url` es la reserva.
  const heroImage = useExerciseImage(form.name, form.image_url, true);

  const fnErrorMessage = functionErrorMessage;

  const generateImageWithAI = async () => {
    const id = initial?.id;
    if (!id) return;
    setImgAiLoading(true);
    try {
      const { data, error } = await supabase.functions.invoke("exercise-video", { body: { exercise_id: id, action:"image" } });
      if (error) {
        toast.error(await fnErrorMessage(error,"No se pudo generar la foto"));
        return;
      }
      if (data?.error) throw new Error(data.error);
      if (!data?.image_url) throw new Error("No se recibió ninguna foto");
      set("image_url", data.image_url);
      onMediaChange?.();
      toast.success("Foto generada");
    } catch (e: unknown) {
      toast.error(errorMessage(e) ||"Error con IA");
    } finally {
      setImgAiLoading(false);
    }
  };


  const generateVideoWithAI = async () => {
    const id = initial?.id;
    if (!id) return;
    setGenLoading(true);
    try {
      const start = await supabase.functions.invoke("exercise-video", { body: { exercise_id: id, action:"create" } });
      if (start.error) {
        toast.error(await fnErrorMessage(start.error,"No se pudo iniciar el vídeo"));
        return;
      }
      if (start.data?.error) throw new Error(start.data.error);
      if (start.data?.paused) {
        toast.info(start.data.message ||"La generación de vídeos está pausada");
        return;
      }
      setGenStatus("Generando vídeo…");
      const deadline = Date.now() + VIDEO_DEADLINE_MS;
      while (Date.now() < deadline) {
        await new Promise((r) => setTimeout(r, 6000));
        const check = await supabase.functions.invoke("exercise-video", { body: { exercise_id: id, action:"check" } });
        if (check.error) {
          toast.error(await fnErrorMessage(check.error,"No se pudo comprobar el vídeo"));
          return;
        }
        const d = check.data;
        if (d?.error) throw new Error(d.error);
        if (d?.status ==="completed" && d.video_url) {
          set("video_url", d.video_url);
          onMediaChange?.();
          setGenStatus(null);
          setGenLoading(false);
          toast.success("Vídeo generado");
          return;
        }
        if (d?.status ==="failed") throw new Error(d.error ||"La generación falló");
        const pct = d?.progress ? Math.round(d.progress * 100) : 0;
        setGenStatus(pct > 0 ?`Generando vídeo… ${pct}%` :"Generando vídeo…");
      }
      throw new Error("El vídeo está tardando más de lo normal. Cierra y vuelve a abrir el ejercicio en un minuto.");
    } catch (e: unknown) {
      toast.error(errorMessage(e) ||"Error con IA");
    } finally {
      setGenStatus(null);
      setGenLoading(false);
    }
  };

  // Carpeta del Drive donde se guarda lo que se sube aquí ("auto" = Ejercicios/Tipo/Músculo).
  const [driveFolder, setDriveFolder] = useState("auto");
  const [driveFolders, setDriveFolders] = useState<DriveFolderOption[]>([]);
  const [driveFiles, setDriveFiles] = useState<DriveExerciseFile[] | null>(null);
  const [drivePicking, setDrivePicking] = useState<string | null>(null);
  useEffect(() => {
    if (open) listExerciseFolders().then(setDriveFolders).catch(() => setDriveFolders([]));
    else setDriveFiles(null);
  }, [open]);
  const autoFolderLabel = exerciseFolderPath(form.exercise_type, form.muscle_group).join(" / ");

  const openDrivePicker = async () => {
    setDriveFiles([]);
    try { setDriveFiles(await listExerciseImages()); }
    catch { toast.error("No se pudo leer el Drive"); setDriveFiles(null); }
  };
  const pickFromDrive = async (f: DriveExerciseFile) => {
    setDrivePicking(f.id);
    try {
      set("image_url", await publishDriveFile(f.file_path));
      setDriveFiles(null);
      toast.success("Imagen elegida del Drive. Guarda el ejercicio para aplicarla.");
    } catch (e: unknown) {
      toast.error(errorMessage(e) || "No se pudo usar ese archivo");
    } finally { setDrivePicking(null); }
  };

  const uploadImage = async (file: File) => {
    setImgUploading(true);
    try {
      const folderId = driveFolder === "auto"
        ? await ensureFolderPath(exerciseFolderPath(form.exercise_type, form.muscle_group))
        : driveFolder;
      const title = form.name?.trim() || file.name.replace(/\.[^.]+$/, "");
      set("image_url", await uploadExerciseFile(file, folderId, title));
      listExerciseFolders().then(setDriveFolders).catch(() => undefined);
      toast.success("Imagen subida y guardada en el Drive");
    } catch (e: unknown) {
      toast.error(errorMessage(e) ||"Error al subir la imagen");
    }
    setImgUploading(false);
  };

  useEffect(() => {
    if (open) {
      setForm(initial ? { ...initial } : {
        name:"", muscle_group:"", exercise_type:"", movement_pattern:"",
        level: 1, priority: 2, stimulus_type:"", load_level:"", fatigue_level:"", recommended_order: 2,
        alternative_id: null, skill_tag: null, progression_order: null, video_url:"",
        is_stable: true, is_progressable: true, high_tension: true,
      });
      setAltSearch("");
    }
  }, [open, initial]);

  const set = <K extends keyof Exercise>(k: K, v: Exercise[K]) => setForm((f) => ({ ...f, [k]: v }));

  /** Estado actual del ejercicio: draft/pending solo se ven aquí; published, en la app del usuario. */
  const shownStatus = form.status ?? "published";
  /** Publicar o volver a borrador, sin cerrar la ficha. La lista se refresca con el nuevo estado. */
  const changeStatus = async () => {
    if (!initial?.id) return;
    const next = shownStatus === "published" ? "draft" : "published";
    setStatusBusy(true);
    const { error } = await supabase.from("exercises").update({
      status: next,
      ...(next === "published" ? { reviewed_at: new Date().toISOString() } : {}),
    }).eq("id", initial.id);
    setStatusBusy(false);
    if (error) { toast.error("No se pudo cambiar el estado"); return; }
    set("status", next);
    onMediaChange?.();
    toast.success(next === "published" ? "Ejercicio publicado" : "Ejercicio vuelto a borrador");
  };

  const autofillWithAI = async () => {
    const name = form.name?.trim();
    if (!name) { toast.error("Escribe un nombre primero"); return; }
    setAiLoading(true);
    try {
      const { data, error } = await supabase.functions.invoke("ai-classify-exercise", { body: { name } });
      if (error) throw error;
      if (data?.error) throw new Error(data.error);
      setForm((f) => ({ ...f, ...data, name: f.name }));
      toast.success("Campos rellenados con IA");
    } catch (e: unknown) {
      toast.error(errorMessage(e) ||"Error con IA");
    }
    setAiLoading(false);
  };

  // Filter exercises for alternative selection: different type, same muscle group preferred
  const altCandidates = useMemo(() => {
    const currentId = initial?.id;
    let candidates = allExercises.filter((e) => e.id !== currentId);
    if (altSearch) {
      const q = altSearch.toLowerCase();
      candidates = candidates.filter((e) => e.name.toLowerCase().includes(q));
    }
    // Sort: same muscle group first, then opposite type first
    const currentType = form.exercise_type;
    candidates.sort((a, b) => {
      const aOpp = currentType && a.exercise_type && a.exercise_type !== currentType ? -1 : 0;
      const bOpp = currentType && b.exercise_type && b.exercise_type !== currentType ? -1 : 0;
      if (aOpp !== bOpp) return aOpp - bOpp;
      const aSame = a.muscle_group === form.muscle_group ? -1 : 0;
      const bSame = b.muscle_group === form.muscle_group ? -1 : 0;
      return aSame - bSame;
    });
    return candidates.slice(0, 20);
  }, [allExercises, initial, altSearch, form.exercise_type, form.muscle_group]);

  const selectedAlt = allExercises.find((e) => e.id === form.alternative_id);

  const allCriteria = (form.is_stable ?? true) && (form.is_progressable ?? true) && (form.high_tension ?? true);
  /** Los criterios que aún están desactivados, por su nombre: el aviso dice cuáles faltan. */
  const pendingCriteria = CRITERIA.filter(({ key }) => !(form[key] ?? true)).map(({ label }) => label);
  const trackingOptions = [
    ["", "Automático", "Se deduce por el nombre y el tipo"],
    ...Object.entries(TRACKING_MODES).map(([k, c]) => [k, TRACKING_LABELS[k], c.description]),
  ] as [string, string, string][];
  const trackingConfig = getExerciseTrackingConfig({
    name: form.name,
    skill_tag: form.skill_tag,
    movement_pattern: form.movement_pattern,
    exercise_type: form.exercise_type,
    tracking_mode: form.tracking_mode,
  });

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="sm:max-w-lg" aria-describedby={undefined} onOpenAutoFocus={skipAutoFocusOnTouch}>
        <DialogHeader>
          <DialogTitle>{initial ? "Editar ejercicio" : "Nuevo ejercicio"}</DialogTitle>
        </DialogHeader>

        {/* Vídeo del ejercicio arriba del todo, o su imagen si aún no tiene vídeo */}
        <div className="min-w-0 w-full">
          <WithImageFallback image={heroImage}>
            {(image) => <ExerciseMedia own video={form.video_url} image={image} name={form.name} className="rounded-sheet" />}
          </WithImageFallback>
        </div>

        <div className="space-y-6 pt-1">
          <FormSection title="Información básica">
            <div>
              <label htmlFor="exercise-name" className="mb-1.5 block type-subhead text-muted-foreground">Nombre</label>
              <div className="flex gap-2">
                <Input
                  id="exercise-name"
                  value={form.name || ""}
                  onChange={(e) => set("name", e.target.value)}
                  placeholder="Press banca"
                  autoCapitalize="sentences"
                  enterKeyHint="done"
                />
                <Button
                  type="button"
                  variant="secondary"
                  aria-label="Clasificar con IA"
                  onClick={() => { void hapticTap(); void autofillWithAI(); }}
                  disabled={aiLoading || !form.name?.trim()}
                  className="shrink-0 gap-1.5 px-3.5"
                >
                  {aiLoading ? <Spinner size="sm" className="text-current" /> : null}
                  Clasificar
                </Button>
              </div>
              <p className="mt-1.5 type-footnote text-muted-foreground">
                Escribe el nombre y pulsa Clasificar para rellenar los campos con IA.
              </p>
            </div>
            <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
              <FormField label="Grupo muscular">
                <SmallSelect
                  value={form.muscle_group || ""}
                  onChange={(v) => set("muscle_group", v)}
                  options={form.muscle_group && !muscleGroups.includes(form.muscle_group)
                    ? [form.muscle_group, ...muscleGroups]
                    : muscleGroups}
                  placeholder="Seleccionar…"
                />
              </FormField>
              <FormField label="Tipo">
                <SmallSelect value={form.exercise_type || ""} onChange={(v) => set("exercise_type", v)} options={EXERCISE_TYPES} placeholder="Tipo…" />
              </FormField>
            </div>
          </FormSection>

          <FormSection title="Clasificación">
            <div className="grid grid-cols-2 gap-3">
              <FormField label="Estímulo">
                <SmallSelect value={form.stimulus_type || ""} onChange={(v) => set("stimulus_type", v)} options={STIMULUS_TYPES} placeholder="Estímulo…" />
              </FormField>
              <FormField label="Nivel">
                <NumSelect value={form.level} onChange={(v) => set("level", v)} options={LEVELS} />
              </FormField>
              <FormField label="Prioridad">
                <NumSelect value={form.priority} onChange={(v) => set("priority", v)} options={PRIORITIES} />
              </FormField>
            </div>
          </FormSection>

          <FormSection title="Parámetros de generación">
            <div className="grid grid-cols-3 gap-2">
              <FormField label="Carga">
                <SmallSelect value={form.load_level || ""} onChange={(v) => set("load_level", v)} options={LOAD_LEVELS} placeholder="—" />
              </FormField>
              <FormField label="Fatiga">
                <SmallSelect value={form.fatigue_level || ""} onChange={(v) => set("fatigue_level", v)} options={FATIGUE_LEVELS} placeholder="—" />
              </FormField>
              <FormField label="Orden">
                <NumSelect value={form.recommended_order} onChange={(v) => set("recommended_order", v)} options={RECOMMENDED_ORDERS} />
              </FormField>
            </div>
          </FormSection>

          <ListGroup
            inset
            header="Criterios obligatorios"
            footer="Si alguno está desactivado, el ejercicio no se incluirá en los planes generados."
          >
            {CRITERIA.map(({ key, label, hint }) => (
              <ListRow
                key={key}
                title={label}
                subtitle={hint}
                trailing={
                  <Switch
                    aria-label={label}
                    checked={form[key] ?? true}
                    onCheckedChange={(v) => { void hapticSelection(); set(key, v); }}
                  />
                }
              />
            ))}
          </ListGroup>

          <div className="space-y-3">
            <ListGroup inset header="Modo de registro">
              {trackingOptions.map(([k, label, desc]) => {
                const active = (form.tracking_mode || "") === k;
                return (
                  <ListRow
                    key={k || "auto"}
                    title={label}
                    subtitle={desc}
                    trailing={active ? <Check className="h-5 w-5 text-primary" strokeWidth={2.5} role="img" aria-label="Seleccionado" /> : undefined}
                    onClick={() => set("tracking_mode", k === "weighted_reps" || k === "bodyweight_reps" || k === "weighted_bodyweight" || k === "seconds_only" || k === "assisted_reps" ? k : null)}
                  />
                );
              })}
            </ListGroup>
            <div>
              <p className="mb-1.5 px-4 type-footnote text-muted-foreground">Así se verá cada serie al registrarla.</p>
              <div className="grid grid-cols-[40px_52px_1fr_1fr_20px] items-center gap-2 rounded-chip bg-secondary px-3 py-2 type-caption1 font-medium text-muted-foreground">
                <span className="truncate">Serie</span>
                <span className="truncate">Previa</span>
                <span className="truncate">{trackingConfig.fixedBodyweight ? "PC" : trackingConfig.weightLabel}</span>
                <span className="truncate">{trackingConfig.valueLabel}</span>
                <Check className="h-3.5 w-3.5" strokeWidth={2.5} aria-hidden="true" />
              </div>
            </div>
          </div>

          <FormSection title="Progresión de skill">
            <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
              <FormField label="Skill">
                <SmallSelect value={form.skill_tag || ""} onChange={(v) => set("skill_tag", v || null)} options={SKILL_TAGS} placeholder="Ninguno" />
              </FormField>
              <FormField label="Orden de progresión">
                <Input
                  type="number"
                  inputMode="numeric"
                  enterKeyHint="done"
                  min={1}
                  max={20}
                  value={form.progression_order ?? ""}
                  onChange={(e) => set("progression_order", e.target.value ? parseInt(e.target.value) : null)}
                  placeholder="1 = básico"
                />
              </FormField>
            </div>
            <Hint>Asigna un skill y un orden para crear cadenas de progresión (1 = más fácil, mayor = más difícil).</Hint>
          </FormSection>

          <section>
            <h3 className="type-group-header px-4 pb-1.5">Imagen del ejercicio</h3>
            <div className="space-y-3">
              <div className="flex items-center gap-3">
                <AdminExerciseThumb name={form.name ?? ""} image={form.image_url} video={form.video_url} muscleGroup={form.muscle_group} size="lg" />
                <p className="min-w-0 flex-1 type-footnote text-muted-foreground">
                  Se mostrará al usuario en su plan. Las fotos generadas con IA usan siempre el mismo estilo que los vídeos.
                </p>
              </div>
              <input
                ref={imageInputRef}
                type="file"
                accept="image/*,.apng"
                className="hidden"
                disabled={imgUploading}
                onChange={(e) => {
                  const f = e.target.files?.[0];
                  if (f) uploadImage(f);
                  e.target.value = "";
                }}
              />
              <div className="space-y-1.5">
                <label htmlFor="exercise-drive-folder" className="block type-subhead text-muted-foreground">Carpeta del Drive</label>
                <select
                  id="exercise-drive-folder"
                  value={driveFolder}
                  onChange={(e) => setDriveFolder(e.target.value)}
                  className={SELECT_CLASS}
                >
                  <option value="auto">Automática: {autoFolderLabel}</option>
                  {driveFolders.map((f) => <option key={f.id} value={f.id}>{f.label}</option>)}
                </select>
              </div>
              <ListGroup inset>
                <ListRow
                  title={<span className="text-primary">Elegir del Drive</span>}
                  onClick={openDrivePicker}
                />
                <ListRow
                  title={<span className="text-primary">{form.image_url ? "Cambiar imagen" : "Subir imagen"}</span>}
                  trailing={imgUploading ? <Spinner size="sm" /> : undefined}
                  disabled={imgUploading}
                  onClick={() => imageInputRef.current?.click()}
                />
                {initial?.id ? (
                  <ListRow
                    title={<span className="text-primary">{form.image_url ? "Otra foto con IA" : "Generar foto con IA"}</span>}
                    trailing={imgAiLoading ? <Spinner size="sm" /> : undefined}
                    disabled={imgAiLoading}
                    onClick={generateImageWithAI}
                  />
                ) : null}
                {form.image_url ? (
                  <ListRow title="Quitar imagen" destructive onClick={() => set("image_url", null)} />
                ) : null}
              </ListGroup>
              {driveFiles && (
                <div className="space-y-2">
                  <div className="flex items-center justify-between">
                    <p className="type-subhead">Imágenes en Drive · Ejercicios</p>
                    <button type="button" className="type-footnote text-muted-foreground" onClick={() => setDriveFiles(null)}>Cerrar</button>
                  </div>
                  {driveFiles.length === 0 ? (
                    <p className="type-footnote text-muted-foreground">No hay imágenes todavía en la carpeta Ejercicios.</p>
                  ) : (
                    <ul className="max-h-64 space-y-1 overflow-y-auto">
                      {driveFiles.map((f) => (
                        <li key={f.id}>
                          <button
                            type="button"
                            disabled={drivePicking !== null}
                            onClick={() => pickFromDrive(f)}
                            className="flex min-h-[44px] w-full items-center justify-between gap-3 rounded-card bg-secondary px-4 py-2 text-left active:opacity-60"
                          >
                            <span className="min-w-0">
                              <span className="block truncate type-body">{f.title}</span>
                              <span className="block truncate type-footnote text-muted-foreground">{f.folder}</span>
                            </span>
                            {drivePicking === f.id ? <Spinner size="sm" /> : null}
                          </button>
                        </li>
                      ))}
                    </ul>
                  )}
                </div>
              )}
            </div>
          </section>

          {initial?.id && <ExerciseMediaOptions exerciseId={initial.id} />}

          <FormSection title="Vídeo del ejercicio">
            <Input
              type="url"
              inputMode="url"
              autoCapitalize="none"
              autoCorrect="off"
              spellCheck={false}
              enterKeyHint="done"
              aria-label="URL del vídeo"
              value={form.video_url || ""}
              onChange={(e) => set("video_url", e.target.value)}
              placeholder="YouTube, Vimeo o MP4 directo (https://…)"
              className="!type-footnote"
            />
            {initial?.id ? (
              <ListGroup inset>
                <ListRow
                  title={<span className="text-primary">{genStatus || (form.video_url ? "Generar otro vídeo con IA" : "Generar vídeo con IA")}</span>}
                  trailing={genLoading ? <Spinner size="sm" /> : undefined}
                  disabled={genLoading}
                  onClick={generateVideoWithAI}
                />
              </ListGroup>
            ) : (
              <Hint>Guarda el ejercicio y después podrás generar su vídeo con IA.</Hint>
            )}
            <Hint>
              Pega cualquier URL de YouTube (incluye Shorts), Vimeo o un .mp4 directo, o genera el vídeo con IA. Se mostrará al usuario en su entrenamiento y se ve arriba, en la cabecera del ejercicio.
            </Hint>
          </FormSection>

          <FormSection title="Alternativa">
            {selectedAlt ? (
              <ListGroup inset>
                <ListRow
                  title={selectedAlt.name}
                  subtitle={[selectedAlt.exercise_type, selectedAlt.muscle_group].filter(Boolean).join(" · ")}
                  trailing={
                    <button
                      type="button"
                      aria-label="Quitar alternativa"
                      onClick={() => { void hapticTap(); set("alternative_id", null); }}
                      className="-mr-3 flex h-11 w-11 items-center justify-center rounded-full text-muted-foreground active:opacity-60"
                    >
                      <X className="h-[18px] w-[18px]" strokeWidth={2} aria-hidden="true" />
                    </button>
                  }
                />
              </ListGroup>
            ) : (
              <>
                <Input
                  type="search"
                  enterKeyHint="search"
                  autoCapitalize="none"
                  autoCorrect="off"
                  spellCheck={false}
                  aria-label="Buscar alternativa"
                  placeholder="Buscar alternativa…"
                  value={altSearch}
                  onChange={(e) => setAltSearch(e.target.value)}
                />
                {altSearch ? (
                  altCandidates.length > 0 ? (
                    <ListGroup inset>
                      <div className="max-h-56 overflow-y-auto overscroll-contain">
                        {altCandidates.map((e) => (
                          <ListRow
                            key={e.id}
                            title={e.name}
                            value={e.exercise_type}
                            onClick={() => { set("alternative_id", e.id); setAltSearch(""); }}
                          />
                        ))}
                      </div>
                    </ListGroup>
                  ) : (
                    <p className="px-4 type-footnote text-muted-foreground">Sin resultados</p>
                  )
                ) : null}
              </>
            )}
          </FormSection>

          {/* Estado: lo que no está publicado no sale en la app del usuario (solo aquí, en el admin). */}
          {initial?.id && (
            <ListGroup
              inset
              header="Visibilidad"
              footer="Publicado: sale en la app del usuario. Borrador: solo aquí, en el admin."
            >
              <ListRow
                title={<span className={shownStatus === "published" ? "text-muted-foreground" : "text-primary"}>
                  {shownStatus === "published" ? "Volver a borrador" : "Publicar"}
                </span>}
                subtitle={STATUS_LABELS[shownStatus] ?? shownStatus}
                trailing={statusBusy ? <Spinner size="sm" /> : undefined}
                disabled={statusBusy}
                onClick={() => void changeStatus()}
              />
            </ListGroup>
          )}

          <div className="space-y-2 pt-2">
            {!allCriteria && (
              <p role="alert" className="text-center type-footnote text-destructive">
                Debe cumplir los 3 criterios obligatorios para añadirse a la biblioteca:{" "}
                {listInSpanish(CRITERIA.map(({ label }) => label))}.{" "}
                {pendingCriteria.length === 1 ? "Falta" : "Faltan"}: {listInSpanish(pendingCriteria)}.
              </p>
            )}
            <Button
              type="button"
              size="lg"
              className="w-full"
              onClick={() => { void hapticTap(); onSave(form); }}
              disabled={loading || !form.name?.trim() || !allCriteria}
            >
              {loading ? <Spinner size="sm" className="text-primary-foreground" /> : null}
              {initial ? "Guardar cambios" : "Añadir ejercicio"}
            </Button>
            {initial && onDelete ? (
              <Button
                type="button"
                variant="plain"
                className="w-full text-destructive"
                onClick={() => { void hapticTap(); onDelete(initial); }}
              >
                Eliminar ejercicio
              </Button>
            ) : null}
          </div>
        </div>
      </DialogContent>
    </Dialog>
  );
};

/* ── Main Component ── */

/** Los filtros de medios de Admin → Ejercicios, iguales en la web y en la app. */
type MediaFilter = "all" | "noImage" | "noVideo" | "complete" | "old";

/** Ejercicios con figura propia incluida en la app (mismo índice que `BundledFigure` en la app nativa). */
const BUNDLED_FIGURE_KEYS = new Set<string>(["press banca", "press inclinado mancuernas", "jalon pecho", "remo unilateral polea", "pec deck", "elevacion lateral unilateral polea", "curl biceps polea", "extension triceps por encima cabeza", "prensa", "extension cuadriceps", "curl femoral sentado", "hip thrust", "abductores maquina", "gemelos maquina", "press inclinado maquina", "press pecho maquina", "aperturas polea", "extension triceps polea", "remo maquina", "pullover polea", "pajaros maquina", "pajaros polea", "curl martillo", "peso muerto rumano mancuernas", "curl femoral", "curl femoral tumbado", "patada gluteo maquina", "aductores maquina", "crunch polea", "elevaciones piernas", "plancha lateral", "serratus punch polea", "respiracion 90 90", "movilidad toracica", "paseo suave"]);
const FIGURE_FILLERS = new Set(["de", "del", "en", "con", "la", "el", "al", "a"]);
const figureKey = (name: string) => name.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase()
  .split(/[^a-z0-9]+/).filter((w) => w && !FIGURE_FILLERS.has(w)).join(" ");
const MEDIA_FILTERS: { key: MediaFilter; label: string }[] = [
  { key: "all", label: "Todos" },
  { key: "noImage", label: "Sin imagen" },
  { key: "noVideo", label: "Sin vídeo" },
  { key: "complete", label: "Completos" },
  // Sin medios nuevos (modo claro, oscuro o transparente) ni figura propia: los de GIF antiguo.
  { key: "old", label: "Solo antiguos" },
];

const ExerciseLibrary = () => {
  const { names: muscleGroupNames } = useMuscleGroups();
  // Los medios por apariencia: la miniatura y el GIF/APNG que de verdad se enseñan en cada fila.
  const { map: lightMedia, light: lightMode } = useLightMedia();
  const [exercises, setExercises] = useState<ExerciseRow[]>([]);
  const [fetched, setFetched] = useState(false);
  const [preview, setPreview] = useState<ExercisePreviewData | null>(null);
  const [loading, setLoading] = useState(false);
  const [mediaBatchOpen, setMediaBatchOpen] = useState(false);
  const [mediaBatch, setMediaBatch] = useState<{ current: number; total: number; exercise: string; task: string; errors: number } | null>(null);
  const [search, setSearch] = useState("");
  const [filterGroup, setFilterGroup] = useState<string | null>(null);
  const [filterType, setFilterType] = useState<string | null>(null);
  /** Estado del ejercicio: "published" es lo que ve el usuario; "" = todos. */
  const [filterStatus, setFilterStatus] = useState("");
  /** Medios: cuántos tienen imagen y vídeo y cuáles no (los mismos filtros que la app). */
  const [filterMedia, setFilterMedia] = useState<MediaFilter>("all");

  // Selección múltiple para borrado masivo
  const [selected, setSelected] = useState<Set<string>>(new Set());
  // Importación y medios plegados (12-2026): la pantalla abre con la lista, no con cinco bloques.
  const [toolsOpen, setToolsOpen] = useState(false);
  const [groupsOpen, setGroupsOpen] = useState(false);
  const [selectMode, setSelectMode] = useState(false);
  const [bulkDeleteOpen, setBulkDeleteOpen] = useState(false);
  const [bulkDeleteAll, setBulkDeleteAll] = useState(false);
  const [bulkDeleting, setBulkDeleting] = useState(false);
  /** Publicando la selección (o todos los filtrados): un proceso a la vez. */
  const [bulkPublishing, setBulkPublishing] = useState(false);

  // Cola de generación: cancelación limpia y espera interrumpible entre sondeos.
  const cancelRef = useRef(false);
  const sleepRef = useRef<{ id: number; resolve: () => void } | null>(null);

  // Dialog state
  const [dialogOpen, setDialogOpen] = useState(false);
  const [editingExercise, setEditingExercise] = useState<ExerciseRow | null>(null);
  const [deleteOpen, setDeleteOpen] = useState(false);
  const [deleteTarget, setDeleteTarget] = useState<{ id: string; name: string } | null>(null);
  /**
   * Las columnas de medios (media_style_version, *_generated_at, media_error)
   * llegan con la migración 20261006130000. Si todavía no está aplicada, la
   * consulta falla: en ese caso seguimos listando la biblioteca sin ellas en vez
   * de dejar la pantalla vacía.
   */
  const [mediaColumnsReady, setMediaColumnsReady] = useState(true);

  const LEGACY_COLUMNS ="id, name, muscle_group, image_url, video_url, exercise_type, movement_pattern, level, priority, stimulus_type, load_level, fatigue_level, recommended_order, alternative_id, skill_tag, progression_order, is_stable, is_progressable, high_tension, tracking_mode";
  const MEDIA_COLUMNS ="media_style_version, image_generated_at, video_generated_at, media_error, video_priority, status";

  const fetchExercises = async () => {
    // Toda la biblioteca, no solo las primeras 1.000 filas que devuelve cada petición.
    const full = await fetchAllRows((from, to) => supabase.from("exercises")
      .select(`${LEGACY_COLUMNS}, ${MEDIA_COLUMNS}`)
      .order("muscle_group").order("recommended_order").order("name").order("id").range(from, to));

    if (!full.error) {
      setMediaColumnsReady(true);
      setExercises((full.data ?? []) as unknown as ExerciseRow[]);
      setFetched(true);
      return;
    }

    console.warn("La biblioteca no pudo leer las columnas de medios; falta la migración", errorMessage(full.error));
    const legacy = await fetchAllRows((from, to) => supabase.from("exercises")
      .select(LEGACY_COLUMNS)
      .order("muscle_group").order("recommended_order").order("name").order("id").range(from, to));
    setMediaColumnsReady(false);
    // Sin el dato de estilo no podemos afirmar que un medio sea antiguo, así que
    // lo damos por actual: no marcamos la biblioteca entera como pendiente.
    setExercises(((legacy.data ?? []) as unknown as ExerciseRow[]).map((row) => ({
      ...row,
      media_style_version: MEDIA_STYLE_VERSION,
    })));
    setFetched(true);
  };

  useEffect(() => { fetchExercises(); }, []);

  // Al desmontar: cancelamos la cola y despertamos la espera pendiente para no
  // dejar timers ni promesas colgando.
  useEffect(() => () => {
    cancelRef.current = true;
    const pending = sleepRef.current;
    if (pending) {
      window.clearTimeout(pending.id);
      sleepRef.current = null;
      pending.resolve();
    }
  }, []);

  const interruptibleSleep = (ms: number) =>
    new Promise<void>((resolve) => {
      if (cancelRef.current) {
        resolve();
        return;
      }
      const id = window.setTimeout(() => {
        sleepRef.current = null;
        resolve();
      }, ms);
      sleepRef.current = { id, resolve };
    });

  const cancelMediaQueue = () => {
    cancelRef.current = true;
    const pending = sleepRef.current;
    if (pending) {
      window.clearTimeout(pending.id);
      sleepRef.current = null;
      pending.resolve();
    }
  };

  const invokeExerciseMedia = async (exerciseId: string, action:"image" |"create" |"check") => {
    const { data, error } = await supabase.functions.invoke("exercise-video", {
      body: { exercise_id: exerciseId, action },
    });
    if (error) {
      let message ="No se pudo generar el recurso";
      try {
        const body = await error.context?.json?.();
        if (body?.error) message = String(body.error);
      } catch {
        // Keep the actionable fallback when the function response is not JSON.
      }
      throw new Error(message);
    }
    if (data?.error) throw new Error(data.error);
    return data;
  };

  /** Cola en serie que nunca se detiene por un error: lo registra y sigue. */
  /** Fotos que aún tienen fondo (todo lo que no es PNG/APNG). */
  const opaqueImages = useMemo(
    () => exercises.filter((e) => e.image_url && !/\.(png|apng)(\?|$)/i.test(e.image_url)),
    [exercises],
  );

  /** «Quitar fondos»: una a una por la edge function (acción `transparent`), sin créditos de IA. */
  const removeBackgrounds = async () => {
    const queue = opaqueImages;
    cancelRef.current = false;
    let errors = 0;
    for (let index = 0; index < queue.length; index++) {
      if (cancelRef.current) break;
      const exercise = queue[index];
      setMediaBatch({ current: index + 1, total: queue.length, exercise: exercise.name, task: "quitando el fondo", errors });
      const { data, error } = await supabase.functions.invoke("exercise-video", { body: { exercise_id: exercise.id, action: "transparent" } });
      if (error || data?.error) { errors++; continue; }
      if (data?.url) setExercises((list) => list.map((item) => (item.id === exercise.id ? { ...item, image_url: data.url } : item)));
    }
    setMediaBatch(null);
    if (errors) toast.error(`Fondos quitados con ${errors} errores. Puedes repetirlo: solo procesa las que faltan.`);
    else toast.success("Fondos quitados");
  };

  /** Ejercicios con clip propio (mp4) y sin animación sin fondo todavía. */
  const unanimated = useMemo(
    () => exercises.filter((e) => e.video_url && /\.(mp4|mov|m4v)(\?|$)/i.test(e.video_url) && !/\.apng(\?|$)/i.test(e.image_url ?? "")),
    [exercises],
  );

  /**
   * «Animar sin fondo»: en este navegador, cada clip se convierte en APNG transparente
   * (`videoToTransparentApng`) y pasa a ser la imagen del ejercicio: web, iPhone y Mac ya la
   * animan, en claro y en oscuro. El vídeo se conserva.
   */
  const animateFromVideos = async () => {
    const queue = unanimated;
    cancelRef.current = false;
    let errors = 0;
    const { videoToTransparentApng } = await import("@/shared/lib/removeBackground");
    for (let index = 0; index < queue.length; index++) {
      if (cancelRef.current) break;
      const exercise = queue[index];
      setMediaBatch({ current: index + 1, total: queue.length, exercise: exercise.name, task: "animando sin fondo", errors });
      try {
        // La grande (ficha y entreno) y la pequeña para las listas (`-thumb.apng`, ver `animationThumb`).
        const [apng, thumb] = await Promise.all([
          videoToTransparentApng(exercise.video_url!),
          videoToTransparentApng(exercise.video_url!, { fps: 8, width: 160 }),
        ]);
        const path = `exercise-images/${exercise.id}-${Date.now()}.apng`;
        const upload = (p: string, blob: Blob) => supabase.storage.from("site-assets").upload(p, blob, { contentType: "image/apng", upsert: true, cacheControl: "31536000" });
        const { error: upErr } = await upload(path, apng);
        if (upErr) throw upErr;
        await upload(path.replace(/\.apng$/, "-thumb.apng"), thumb);
        const url = supabase.storage.from("site-assets").getPublicUrl(path).data.publicUrl;
        const { error: updErr } = await supabase.from("exercises").update({ image_url: url }).eq("id", exercise.id);
        if (updErr) throw updErr;
        const old = siteAssetPath(exercise.image_url, "exercise-images/");
        if (old) void supabase.storage.from("site-assets").remove(/\.apng$/.test(old) ? [old, old.replace(/\.apng$/, "-thumb.apng")] : [old]);
        setExercises((list) => list.map((item) => (item.id === exercise.id ? { ...item, image_url: url } : item)));
      } catch {
        errors++;
      }
    }
    setMediaBatch(null);
    if (errors) toast.error(`Animaciones listas con ${errors} errores. Puedes repetirlo: solo procesa las que faltan.`);
    else toast.success("Animaciones sin fondo listas");
  };

  const generatePendingMedia = async () => {
    const queue = pendingQueue;
    if (queue.length === 0) {
      setMediaBatchOpen(false);
      toast.success("No hay medios pendientes con los filtros actuales.");
      return;
    }

    setMediaBatchOpen(false);
    cancelRef.current = false;
    const total = queue.length;
    let completed = 0;
    let errors = 0;
    let videosPaused = false;

    for (let index = 0; index < total; index++) {
      if (cancelRef.current) break;
      const exercise = queue[index];
      const setProgress = (task: string) =>
        setMediaBatch({ current: index + 1, total, exercise: exercise.name, task, errors });

      try {
        const oldStyle = hasOutdatedMedia(exercise);

        if (!exercise.image_url || oldStyle) {
          setProgress("Generando imagen");
          const image = await invokeExerciseMedia(exercise.id,"image");
          if (!image?.image_url) throw new Error("La IA no devolvió una imagen.");
          setExercises((current) => current.map((item) => item.id === exercise.id
            ? { ...item, image_url: image.image_url, media_style_version: MEDIA_STYLE_VERSION, image_generated_at: new Date().toISOString(), media_error: null }
            : item));
        }
        if (cancelRef.current) break;

        if (!videosPaused && (!exercise.video_url || oldStyle)) {
          setProgress("Generando técnica en vídeo");
          const started = await invokeExerciseMedia(exercise.id,"create");
          if (started?.paused) {
            // Vídeos pausados en Claves de IA: seguimos solo con las fotos.
            videosPaused = true;
            completed++;
            continue;
          }
          const deadline = Date.now() + VIDEO_DEADLINE_MS;
          let completedVideoUrl: string | null = null;
          while (Date.now() < deadline && !cancelRef.current) {
            await interruptibleSleep(6000);
            if (cancelRef.current) break;
            const status = await invokeExerciseMedia(exercise.id,"check");
            if (status?.status ==="failed") throw new Error(status.error ||"La generación del vídeo falló.");
            if (status?.status ==="completed" && status.video_url) {
              completedVideoUrl = status.video_url;
              break;
            }
            const progress = status?.progress ?` (${Math.round(status.progress * 100)}%)` :"";
            setProgress(`Generando técnica en vídeo${progress}`);
          }
          if (cancelRef.current) break;
          if (!completedVideoUrl) throw new Error("El vídeo sigue generándose. Puedes reanudar la cola más tarde; el trabajo se reanudará.");
          setExercises((current) => current.map((item) => item.id === exercise.id
            ? { ...item, video_url: completedVideoUrl, media_style_version: MEDIA_STYLE_VERSION, video_generated_at: new Date().toISOString(), media_error: null }
            : item));
        }

        completed++;
      } catch (error) {
        errors++;
        const message = error instanceof Error ? error.message : "No se pudo completar la generación.";
        if (/credit limit|sin créditos|sin saldo|402/i.test(message)) {
          // Sin saldo o límite mensual alcanzado: parar la cola en vez de fallar 271 veces.
          toast.error("Se ha alcanzado el límite de créditos de IA. La cola se ha detenido.");
          break;
        }
        if (/no disponibles|404/i.test(message)) {
          // El modelo de vídeo no existe para esta cuenta: seguir solo con fotos.
          videosPaused = true;
          toast.error(`${message}. Se seguirá solo con las fotos.`);
          continue;
        }
        console.error(`No se pudieron generar los medios de "${exercise.name}"`, error);
        // El error se guarda en la fila (media_error) y la cola continúa.
        setExercises((current) => current.map((item) => item.id === exercise.id ? { ...item, media_error: message } : item));
        toast.error(`${exercise.name}: ${message}`);
      }
    }

    const cancelled = cancelRef.current;
    cancelRef.current = false;
    setMediaBatch(null);
    void fetchExercises();
    const detail =`${completed}/${total} · errores: ${errors}`;
    if (cancelled) toast.info(`Cola cancelada (${detail}).`);
    else if (errors > 0) toast.warning(`Medios generados con incidencias (${detail}).`);
    else toast.success(`Medios generados (${detail}).`);
  };

  /** Lo que dejan la búsqueda y los filtros de músculo y tipo: sobre eso cuentan los demás filtros. */
  const base = useMemo(() => {
    let result = exercises;
    if (search) {
      const q = search.toLowerCase();
      result = result.filter((e) => e.name.toLowerCase().includes(q));
    }
    if (filterGroup) result = result.filter((e) => (e.muscle_group ||"Sin grupo") === filterGroup);
    if (filterType) result = result.filter((e) => e.exercise_type === filterType);
    return result;
  }, [exercises, search, filterGroup, filterType]);

  /** Cuántos hay de cada estado (sin aplicar el estado elegido), para el selector. */
  const statusCounts = useMemo(() => {
    const counts: Record<string, number> = {};
    base.forEach((e) => { const s = e.status || "published"; counts[s] = (counts[s] ?? 0) + 1; });
    return counts;
  }, [base]);

  /** Con el estado elegido: de aquí salen la lista y las cuentas de medios. */
  const byStatus = useMemo(
    () => (filterStatus ? base.filter((e) => (e.status || "published") === filterStatus) : base),
    [base, filterStatus],
  );

  /** La miniatura que se enseña: el medio de la apariencia y, si no hay, `image_url`. */
  const thumbOf = useCallback((e: ExerciseRow) => pickExerciseImage(lightMedia, e.name, e.image_url, lightMode, false), [lightMedia, lightMode]);
  /** Lo que se mueve: el GIF/APNG de la ficha (o de la lista) o un vídeo que ya sea animación. */
  const hasAnimation = useCallback((e: ExerciseRow) =>
    isAnimatedImage(pickExerciseImage(lightMedia, e.name, e.image_url, lightMode, true)) || isAnimatedImage(e.video_url), [lightMedia, lightMode]);

  /** ¿Tiene medios nuevos (los de Admin → Ejercicios) o figura propia en la app? */
  const hasNewMedia = useCallback((e: ExerciseRow) => {
    const m = lightMedia;
    return Boolean(m && (m.light[e.name] || m.dark[e.name] || m.plain[e.name])) || BUNDLED_FIGURE_KEYS.has(figureKey(e.name));
  }, [lightMedia]);

  /** Cuántos tienen miniatura y animación y cuántos no, para las píldoras (como en la app). */
  const mediaCounts = useMemo((): Record<MediaFilter, number> => ({
    all: byStatus.length,
    noImage: byStatus.filter((e) => !thumbOf(e)).length,
    noVideo: byStatus.filter((e) => !hasAnimation(e)).length,
    complete: byStatus.filter((e) => Boolean(thumbOf(e)) && hasAnimation(e)).length,
    old: lightMedia ? byStatus.filter((e) => !hasNewMedia(e)).length : 0,
  }), [byStatus, thumbOf, hasAnimation, hasNewMedia, lightMedia]);

  const filtered = useMemo(() => {
    switch (filterMedia) {
      case "noImage": return byStatus.filter((e) => !thumbOf(e));
      case "noVideo": return byStatus.filter((e) => !hasAnimation(e));
      case "complete": return byStatus.filter((e) => Boolean(thumbOf(e)) && hasAnimation(e));
      // Hasta que carguen los medios nuevos no se filtra nada: así nunca sale todo como «antiguo».
      case "old": return lightMedia ? byStatus.filter((e) => !hasNewMedia(e)) : [];
      default: return byStatus;
    }
  }, [byStatus, filterMedia, thumbOf, hasAnimation, hasNewMedia, lightMedia]);

  /** Los filtrados que aún no están publicados: lo que hará «Publicar todos». */
  const unpublishedCount = useMemo(
    () => filtered.filter((e) => (e.status ?? "published") !== "published").length,
    [filtered],
  );

  // Pintado progresivo: 30 filas al instante, el resto al acercarse al final.
  const [visibleCount, setVisibleCount] = useState(30);
  const sentinelRef = useRef<HTMLDivElement | null>(null);
  useEffect(() => { setVisibleCount(30); }, [search, filterGroup, filterType, filterStatus, filterMedia]);
  useEffect(() => {
    const node = sentinelRef.current;
    if (!node) return;
    const io = new IntersectionObserver((entries) => {
      if (entries.some((e) => e.isIntersecting)) setVisibleCount((c) => c + 40);
    }, { rootMargin: "600px" });
    io.observe(node);
    return () => io.disconnect();
  }, [visibleCount, filtered.length]);

  /** Pendientes visibles: lo que realmente procesará el botón"Generar pendientes". */
  /** Los ejercicios clave (video_priority) van primero, el resto conserva su orden. */
  const pendingQueue = useMemo(
    () => filtered.filter(needsGeneration).sort((a, b) => (a.video_priority ?? 99) - (b.video_priority ?? 99)),
    [filtered],
  );

  const pendingCounts = useMemo(() => ({
    missingImage: pendingQueue.filter((e) => !e.image_url).length,
    missingVideo: pendingQueue.filter((e) => !e.video_url).length,
    oldStyle: pendingQueue.filter(hasOutdatedMedia).length,
  }), [pendingQueue]);

  const groupCounts = useMemo(() => {
    const counts: Record<string, number> = {};
    exercises.forEach((e) => {
      const g = e.muscle_group ||"Sin grupo";
      counts[g] = (counts[g] || 0) + 1;
    });
    return counts;
  }, [exercises]);

  // Filtro: el catálogo editable y, por si acaso, cualquier grupo antiguo que ya usen los ejercicios.
  const groupOptions = useMemo(() => {
    const names = new Set<string>([...muscleGroupNames, ...Object.keys(groupCounts)]);
    return [...names].sort((a, b) => a.localeCompare(b, "es"));
  }, [muscleGroupNames, groupCounts]);

  const handleSave = async (form: Partial<Exercise>) => {
    if (!(form.is_stable ?? true) || !(form.is_progressable ?? true) || !(form.high_tension ?? true)) {
      toast.error("El ejercicio debe ser estable, progresable y de alta tensión para añadirse a la biblioteca.");
      return;
    }
    setLoading(true);
    const payload = {
      name: form.name?.trim() ||"",
      muscle_group: form.muscle_group || null,
      exercise_type: form.exercise_type || null,
      movement_pattern: form.movement_pattern || null,
      level: form.level ?? 1,
      priority: form.priority ?? 2,
      stimulus_type: form.stimulus_type || null,
      load_level: form.load_level || null,
      fatigue_level: form.fatigue_level || null,
      recommended_order: form.recommended_order ?? 2,
      alternative_id: form.alternative_id || null,
      skill_tag: form.skill_tag || null,
      progression_order: form.progression_order ?? null,
      video_url: form.video_url?.trim() || null,
      image_url: form.image_url || null,
      is_stable: form.is_stable ?? true,
      is_progressable: form.is_progressable ?? true,
      high_tension: form.high_tension ?? true,
      tracking_mode: form.tracking_mode || null,
    };

    if (editingExercise) {
      const { error } = await supabase.from("exercises").update(payload).eq("id", editingExercise.id);
      // Imagen quitada o cambiada: fuera la copia vieja del Drive (la nueva se copia abajo).
      if (!error && (editingExercise.image_url || null) !== payload.image_url) await removeExerciseFromDrive([editingExercise.id]).catch(() => undefined);
      // Renombrar deja el nombre anterior como alias: Progreso y Récords guardan nombres en sus
      // filas y así siguen encontrando esta ficha (y su foto) sin migrar datos.
      if (!error && payload.name && payload.name !== editingExercise.name) {
        const { data: current } = await supabase.from("exercises").select("alt_names").eq("id", editingExercise.id).maybeSingle();
        const altNames = withExerciseAlias((current?.alt_names as string[] | null) ?? [], editingExercise.name, payload.name);
        await supabase.from("exercises").update({ alt_names: altNames }).eq("id", editingExercise.id);
        reloadExerciseIdentity();
      }
      if (!error) { toast.success("Ejercicio actualizado"); } else { toast.error("Error al actualizar"); }
    } else {
      const { error } = await supabase.from("exercises").insert(payload);
      if (!error) { toast.success("Ejercicio añadido"); } else { toast.error("Error al añadir"); }
    }
    setDialogOpen(false);
    setEditingExercise(null);
    fetchExercises();
    if (payload.image_url) {
      const { data: saved } = await supabase.from("exercises").select("id, name, exercise_type, muscle_group, image_url").eq("name", payload.name).limit(1);
      if (saved?.length) void syncLibraryToDrive(saved as never).catch((e) => console.warn("Drive sync", e));
    }
    setLoading(false);
  };

  const [driveSyncing, setDriveSyncing] = useState(false);

  const deleteExercise = async (id: string) => {
    const target = exercises.find((exercise) => exercise.id === id);
    const { error } = await supabase.from("exercises").delete().eq("id", id);
    if (error) {
      toast.error("Error al eliminar");
      return;
    }
    setExercises((e) => e.filter((ex) => ex.id !== id));
    void removeExerciseFromDrive([id]).catch(() => undefined);
    // Higiene de medios: primero se borra la fila (revoca el acceso) y después
    // los objetos del bucket. Si la limpieza falla, el ejercicio ya no existe.
    const orphanPaths = [
      siteAssetPath(target?.image_url,"exercise-images/"),
      siteAssetPath(target?.video_url,"exercise-videos/"),
    ].filter((path): path is string => Boolean(path));
    if (orphanPaths.length > 0) {
      const { error: cleanupError } = await supabase.storage.from("site-assets").remove(orphanPaths);
      if (cleanupError) console.warn("No se pudieron limpiar los medios del ejercicio eliminado", cleanupError);
    }
    toast.success("Ejercicio eliminado");
  };

  /** Publica en lotes de 50 (como el borrado): la selección o todos los filtrados que no lo estén. */
  const publishExercises = async (ids: string[]) => {
    if (ids.length === 0 || bulkPublishing) return;
    setBulkPublishing(true);
    let published = 0;
    try {
      for (let i = 0; i < ids.length; i += 50) {
        const chunk = ids.slice(i, i + 50);
        const { error } = await supabase.from("exercises")
          .update({ status: "published", reviewed_at: new Date().toISOString() })
          .in("id", chunk);
        if (error) continue;
        published += chunk.length;
        setExercises((list) => list.map((e) => (chunk.includes(e.id) ? { ...e, status: "published" } : e)));
      }
    } finally {
      setBulkPublishing(false);
      setSelected(new Set());
      if (published > 0) toast.success(`${published} ejercicio${published !== 1 ? "s" : ""} publicado${published !== 1 ? "s" : ""}`);
      if (published < ids.length) toast.error(`${ids.length - published} no se pudieron publicar`);
    }
  };

  /** Eliminación masiva: borra los seleccionados o todos los filtrados en lotes de 50. */
  const bulkDeleteExercises = async (ids: string[]) => {
    setBulkDeleting(true);
    let deleted = 0;
    let errors = 0;
    try {
      // Lotes de 50 para no saturar PostgREST
      for (let i = 0; i < ids.length; i += 50) {
        const chunk = ids.slice(i, i + 50);
        const targets = exercises.filter((e) => chunk.includes(e.id));
        const { error } = await supabase.from("exercises").delete().in("id", chunk);
        if (error) { errors += chunk.length; continue; }
        deleted += chunk.length;
        void removeExerciseFromDrive(chunk).catch(() => undefined);
        setExercises((e) => e.filter((ex) => !chunk.includes(ex.id)));
        // Limpieza de medios en paralelo (no bloquea el flujo si falla)
        const orphanPaths = targets.flatMap((t) => [
          siteAssetPath(t.image_url, "exercise-images/"),
          siteAssetPath(t.video_url, "exercise-videos/"),
        ]).filter((p): p is string => Boolean(p));
        if (orphanPaths.length > 0) {
          void supabase.storage.from("site-assets").remove(orphanPaths);
        }
      }
    } finally {
      setBulkDeleting(false);
      setBulkDeleteOpen(false);
      setSelected(new Set());
      setSelectMode(false);
      if (errors > 0) toast.error(`${deleted} eliminados, ${errors} con error`);
      else toast.success(`${deleted} ejercicio${deleted !== 1 ? "s" : ""} eliminado${deleted !== 1 ? "s" : ""}`);
    }
  };

  const openEditor = (exercise: ExerciseRow) => {
    setEditingExercise(exercise);
    setDialogOpen(true);
  };

  const requestDelete = (exercise: Exercise) => {
    setDeleteTarget({ id: exercise.id, name: exercise.name });
    setDialogOpen(false);
    setEditingExercise(null);
    setDeleteOpen(true);
  };

  return (
    <div className="space-y-5">
      <div className="flex flex-wrap items-center justify-between gap-x-3 gap-y-1">
        <p className="type-subhead text-muted-foreground">
          {fetched ? `${filtered.length} de ${exercises.length} ejercicios` : null}
        </p>
        <div className="flex items-center gap-2">
          {/* Modo selección */}
          <Button
            type="button"
            variant={selectMode ? "secondary" : "plain"}
            size="sm"
            className="h-11 px-3"
            onClick={() => {
              void hapticTap();
              if (selectMode) { setSelectMode(false); setSelected(new Set()); }
              else setSelectMode(true);
            }}
          >
            {selectMode ? <><X className="mr-1.5 h-4 w-4" /> Cancelar</> : <><CheckSquare className="mr-1.5 h-4 w-4" /> Seleccionar</>}
          </Button>
          {!mediaBatch && (
            <Button
              type="button"
              variant="plain"
              size="sm"
              className="h-11 px-3"
              disabled={pendingQueue.length === 0 || !mediaColumnsReady}
              onClick={() => { void hapticTap(); setMediaBatchOpen(true); }}
            >
              Generar pendientes ({pendingQueue.length})
            </Button>
          )}
          {/* Sin IA: quita el fondo liso de las fotos actuales (PNG transparente, igual en claro y oscuro). */}
          {opaqueImages.length > 0 && (
            <Button
              type="button"
              variant="plain"
              size="sm"
              className="h-11 px-3"
              disabled={mediaBatch !== null}
              onClick={() => { void hapticTap(); void removeBackgrounds(); }}
            >
              Quitar fondos ({opaqueImages.length})
            </Button>
          )}
          {/* Sin IA: el clip de técnica pasa a animación sin fondo (APNG), la que se ve en toda la app. */}
          {unanimated.length > 0 && (
            <Button
              type="button"
              variant="plain"
              size="sm"
              className="h-11 px-3"
              disabled={mediaBatch !== null}
              onClick={() => { void hapticTap(); void animateFromVideos(); }}
            >
              Animar sin fondo ({unanimated.length})
            </Button>
          )}
        </div>
      </div>

      {/* Barra flotante de selección */}
      {selectMode && (
        <div className="sticky top-0 z-20 flex flex-wrap items-center gap-2 rounded-card bg-card px-4 py-3 shadow-[0_8px_18px_-12px_rgba(0,0,0,0.35)]">
          <button
            type="button"
            className="flex items-center gap-1.5 type-subhead font-medium text-muted-foreground"
            onClick={() => {
              void hapticSelection();
              if (selected.size === filtered.length) setSelected(new Set());
              else setSelected(new Set(filtered.map((e) => e.id)));
            }}
          >
            {selected.size === filtered.length && filtered.length > 0
              ? <CheckSquare className="h-4 w-4 text-primary" />
              : <Square className="h-4 w-4" />}
            {selected.size === 0 ? "Seleccionar todos" : `${selected.size} seleccionado${selected.size !== 1 ? "s" : ""}`}
          </button>
          <div className="ml-auto flex flex-wrap items-center gap-2">
            {selected.size > 0 && (
              <Button
                type="button"
                variant="secondary"
                size="sm"
                className="h-9"
                disabled={bulkPublishing}
                onClick={() => { void hapticTap(); void publishExercises([...selected]); }}
              >
                {bulkPublishing ? <Spinner size="sm" className="mr-1.5" /> : <Check className="mr-1.5 h-4 w-4" />}
                Publicar {selected.size}
              </Button>
            )}
            {unpublishedCount > 0 && (
              <Button
                type="button"
                variant="plain"
                size="sm"
                className="h-9 text-primary"
                disabled={bulkPublishing}
                onClick={() => { void hapticTap(); void publishExercises(filtered.filter((e) => (e.status ?? "published") !== "published").map((e) => e.id)); }}
              >
                Publicar todos ({unpublishedCount})
              </Button>
            )}
            {selected.size > 0 && (
              <Button
                type="button"
                variant="destructive"
                size="sm"
                className="h-9"
                onClick={() => { void hapticTap(); setBulkDeleteAll(false); setBulkDeleteOpen(true); }}
              >
                <Trash2 className="mr-1.5 h-4 w-4" />
                Eliminar {selected.size}
              </Button>
            )}
            <Button
              type="button"
              variant="plain"
              size="sm"
              className="h-9 text-destructive"
              onClick={() => { void hapticTap(); setBulkDeleteAll(true); setBulkDeleteOpen(true); }}
            >
              Eliminar todos ({filtered.length})
            </Button>
          </div>
        </div>
      )}

      {mediaBatch && (
        <div className="space-y-2">
          <div className="flex items-center justify-between gap-3">
            <p role="status" className="min-w-0 type-footnote text-muted-foreground">
              {mediaBatch.current}/{mediaBatch.total} · errores: {mediaBatch.errors} · {mediaBatch.exercise}: {mediaBatch.task}
            </p>
            <Button
              type="button"
              variant="plain"
              size="sm"
              className="-mr-3 h-11 shrink-0 px-3"
              onClick={() => { void hapticTap(); cancelMediaQueue(); }}
            >
              Cancelar
            </Button>
          </div>
          <Progress value={((mediaBatch.current - 1) / mediaBatch.total) * 100} aria-label="Progreso de la cola de medios" />
        </div>
      )}

      {/* Grupos musculares: el catálogo que usa el formulario y el filtro. */}
      <button
        type="button"
        aria-expanded={groupsOpen}
        aria-controls="library-muscle-groups"
        onClick={() => { void hapticTap(); setGroupsOpen((v) => !v); }}
        className="flex min-h-14 w-full items-center gap-3 rounded-[22px] bg-card px-5 py-3 text-left transition-colors hover:bg-card/80"
      >
        <span className="min-w-0 flex-1">
          <span className="block type-headline">Grupos musculares</span>
          <span className="block truncate type-footnote text-muted-foreground">Añadir, renombrar, ordenar o eliminar grupos</span>
        </span>
        <span className="shrink-0 rounded-full bg-secondary px-2.5 py-1 type-caption1 font-semibold text-muted-foreground">
          {muscleGroupNames.length}
        </span>
        <ChevronRight aria-hidden="true" className={`h-5 w-5 shrink-0 text-muted-foreground transition-transform duration-200 ${groupsOpen ? "rotate-90" : ""}`} />
      </button>

      {groupsOpen && (
        <div id="library-muscle-groups" className="animate-in fade-in-0 duration-200">
          <MuscleGroupsEditor onChanged={fetchExercises} />
        </div>
      )}

      {/* Una sola fila, como en Ajustes de iOS: al tocarla se despliegan las herramientas. */}
      <button
        type="button"
        aria-expanded={toolsOpen}
        aria-controls="library-tools"
        onClick={() => { void hapticTap(); setToolsOpen((v) => !v); }}
        className="flex min-h-14 w-full items-center gap-3 rounded-[22px] bg-card px-5 py-3 text-left transition-colors hover:bg-card/80"
      >
        <span className="min-w-0 flex-1">
          <span className="block type-headline">Importar y medios</span>
          <span className="block truncate type-footnote text-muted-foreground">Catálogo base, Gym Visual, fotos por apariencia, vídeos y clips</span>
        </span>
        <ChevronRight aria-hidden="true" className={`h-5 w-5 shrink-0 text-muted-foreground transition-transform duration-200 ${toolsOpen ? "rotate-90" : ""}`} />
      </button>

      {toolsOpen && (
        <div id="library-tools" className="space-y-4 animate-in fade-in-0 duration-200">
          <CatalogImport onChanged={() => void fetchExercises()} />
          <GymVisualImport onChanged={() => void fetchExercises()} />
          <ThemeFolderImport />
          {/* Vídeos de los ejercicios que usan los planes: cuenta, coste, confirmación y uno a uno. */}
          {fetched && <PlanVideos onChanged={() => void fetchExercises()} />}
          {/* Clips propios: un .zip o una carpeta con un vídeo por ejercicio. */}
          {fetched && <ClipUpload exercises={exercises} mediaColumns={mediaColumnsReady} onChanged={() => void fetchExercises()} />}
        </div>
      )}

      {!mediaColumnsReady && (
        <p role="status" className="type-footnote text-muted-foreground">
          Faltan las columnas de medios en la base de datos: aplica supabase db push para activar la generación y el marcado de estilos y errores.
        </p>
      )}

      <Button
        type="button"
        size="lg"
        className="w-full md:w-auto"
        onClick={() => { void hapticTap(); setEditingExercise(null); setDialogOpen(true); }}
      >
        Nuevo ejercicio
      </Button>

      <Button
        type="button"
        variant="outline"
        size="lg"
        className="w-full md:w-auto"
        disabled={driveSyncing}
        onClick={async () => {
          setDriveSyncing(true);
          try {
            const r = await syncLibraryToDrive(exercises, muscleGroupNames);
            toast.success(`Drive sincronizado: ${r.copied} copiados, ${r.moved} movidos${r.failed ? `, ${r.failed} con error` : ""}`);
          } catch { toast.error("No se pudo sincronizar con el Drive"); }
          setDriveSyncing(false);
        }}
      >
        {driveSyncing ? "Sincronizando…" : "Sincronizar con Drive"}
      </Button>

      <div className="relative">
        <Search
          className="pointer-events-none absolute left-3 top-1/2 h-[18px] w-[18px] -translate-y-1/2 text-muted-foreground"
          strokeWidth={2}
          aria-hidden="true"
        />
        <Input
          type="search"
          enterKeyHint="search"
          autoCapitalize="none"
          autoCorrect="off"
          spellCheck={false}
          aria-label="Buscar ejercicio"
          className="pl-10 pr-11 [&::-webkit-search-cancel-button]:hidden [&::-webkit-search-decoration]:hidden"
          placeholder="Buscar ejercicio…"
          value={search}
          onChange={(e) => setSearch(e.target.value)}
        />
        {search && (
          <button
            type="button"
            aria-label="Borrar búsqueda"
            onClick={() => { void hapticTap(); setSearch(""); }}
            className="absolute right-0 top-1/2 flex h-11 w-11 -translate-y-1/2 items-center justify-center text-muted-foreground active:opacity-60"
          >
            <X className="h-[18px] w-[18px]" strokeWidth={2} aria-hidden="true" />
          </button>
        )}
      </div>

      <div className="grid grid-cols-1 gap-3 sm:grid-cols-3">
        <label className="block min-w-0">
          <span className="mb-1.5 block type-subhead text-muted-foreground">Músculo</span>
          <select
            className={SELECT_CLASS}
            value={filterGroup ?? ""}
            onChange={(event) => { void hapticSelection(); setFilterGroup(event.target.value || null); }}
            aria-label="Filtrar ejercicios por músculo"
          >
            <option value="">Todos</option>
            {groupOptions.map((group) => (
              <option key={group} value={group}>
                {groupCounts[group] ? `${group} · ${groupCounts[group]}` : group}
              </option>
            ))}
          </select>
        </label>
        <label className="block min-w-0">
          <span className="mb-1.5 block type-subhead text-muted-foreground">Tipo</span>
          <select
            className={SELECT_CLASS}
            value={filterType ?? ""}
            onChange={(event) => { void hapticSelection(); setFilterType(event.target.value || null); }}
            aria-label="Filtrar ejercicios por tipo"
          >
            <option value="">Todos</option>
            {EXERCISE_TYPES.map((type) => <option key={type} value={type}>{type}</option>)}
          </select>
        </label>
        {/* El estado: solo published/archived salen en la app del usuario; los borradores, aquí. */}
        <label className="block min-w-0">
          <span className="mb-1.5 block type-subhead text-muted-foreground">Estado</span>
          <select
            className={SELECT_CLASS}
            value={filterStatus}
            onChange={(event) => { void hapticSelection(); setFilterStatus(event.target.value); }}
            aria-label="Filtrar ejercicios por estado"
          >
            <option value="">Todos</option>
            {(["published", "draft", "pending", "archived"] as const).map((status) => (
              <option key={status} value={status}>
                {STATUS_LABELS[status]}{statusCounts[status] ? ` · ${statusCounts[status]}` : ""}
              </option>
            ))}
          </select>
        </label>
      </div>

      {/* Medios: cuántos tienen vídeo (e imagen) y cuáles no; tocar una píldora filtra la lista. */}
      <div
        role="group"
        aria-label="Filtrar ejercicios por medios"
        className="-mx-1 flex gap-2 overflow-x-auto px-1 pb-1 [scrollbar-width:none] [&::-webkit-scrollbar]:hidden"
      >
        {MEDIA_FILTERS.map(({ key, label }) => {
          const active = filterMedia === key;
          return (
            <button
              key={key}
              type="button"
              aria-pressed={active}
              aria-label={`${label}, ${mediaCounts[key]}`}
              onClick={() => { void hapticSelection(); setFilterMedia(key); }}
              className={cn(
                "min-h-11 shrink-0 snap-start rounded-full px-4 type-subhead font-medium transition-[background-color,color,transform] duration-150 active:scale-[0.97]",
                active ? "bg-primary/15 font-semibold text-primary" : "bg-secondary text-foreground active:bg-accent",
              )}
            >
              {label} · {mediaCounts[key].toLocaleString("es-ES")}
            </button>
          );
        })}
      </div>

      {!fetched ? (
        <div className="flex justify-center py-12"><Spinner size="lg" /></div>
      ) : filtered.length > 0 ? (
        <>
        <ListGroup>
          {filtered.slice(0, visibleCount).map((ex) => (
            <ListRow
              key={ex.id}
              leading={
                <div className="relative flex items-center gap-2">
                  {selectMode && (
                    <button
                      type="button"
                      aria-label={selected.has(ex.id) ? `Deseleccionar ${ex.name}` : `Seleccionar ${ex.name}`}
                      onClick={(e) => {
                        e.stopPropagation();
                        void hapticSelection();
                        setSelected((prev) => {
                          const next = new Set(prev);
                          if (next.has(ex.id)) next.delete(ex.id); else next.add(ex.id);
                          return next;
                        });
                      }}
                      className="flex h-8 w-8 shrink-0 items-center justify-center rounded-full"
                    >
                      {selected.has(ex.id)
                        ? <CheckSquare className="h-5 w-5 text-primary" />
                        : <Square className="h-5 w-5 text-muted-foreground" />}
                    </button>
                  )}
                  <AdminExerciseThumb name={ex.name} image={ex.image_url} video={ex.video_url} muscleGroup={ex.muscle_group} />
                </div>
              }
              title={ex.name}
              subtitle={<ExerciseMeta exercise={ex} />}
              trailing={
                <div className="flex items-center gap-0">
                  {(ex.video_url || ex.image_url) && (
                    <button
                      type="button"
                      aria-label={`Ver el vídeo de ${ex.name}`}
                      onClick={(e) => {
                        e.stopPropagation();
                        void hapticTap();
                        setPreview({
                          name: ex.name,
                          image: ex.image_url,
                          video: ex.video_url,
                          pattern: ex.movement_pattern,
                          stimulus: ex.stimulus_type,
                          load: ex.load_level,
                          detail: [ex.muscle_group, ex.exercise_type].filter(Boolean).join(" · ") || null,
                        });
                      }}
                      className="flex h-11 w-11 items-center justify-center rounded-full text-muted-foreground active:opacity-60"
                    >
                      <Play className="h-[18px] w-[18px]" strokeWidth={2} aria-hidden="true" />
                    </button>
                  )}
                  <button
                    type="button"
                    aria-label={`Eliminar ${ex.name}`}
                    onClick={(e) => {
                      e.stopPropagation();
                      void hapticTap();
                      setDeleteTarget({ id: ex.id, name: ex.name });
                      setDeleteOpen(true);
                    }}
                    className="-mr-2 flex h-11 w-11 items-center justify-center rounded-full text-muted-foreground hover:text-destructive active:opacity-60"
                  >
                    <Trash2 className="h-[17px] w-[17px]" strokeWidth={2} aria-hidden="true" />
                  </button>
                </div>
              }
              onClick={() => {
                if (selectMode) {
                  void hapticSelection();
                  setSelected((prev) => {
                    const next = new Set(prev);
                    if (next.has(ex.id)) next.delete(ex.id); else next.add(ex.id);
                    return next;
                  });
                } else {
                  openEditor(ex);
                }
              }}
            />
          ))}
        </ListGroup>
        {visibleCount < filtered.length && (
          <div ref={sentinelRef} className="flex justify-center py-6 type-footnote text-muted-foreground">
            Cargando más…
          </div>
        )}
        </>
      ) : (
        <EmptyState
          icon={exercises.length === 0 ? Dumbbell : Search}
          title={exercises.length === 0 ? "Aún no hay ejercicios" : "Sin resultados"}
          description={exercises.length === 0 ? "Añade el primero con el botón Nuevo ejercicio." : "Prueba con otra búsqueda o cambia los filtros."}
        />
      )}

      {/* Form Dialog */}
      <ExerciseFormDialog
        open={dialogOpen}
        onOpenChange={(v) => { setDialogOpen(v); if (!v) setEditingExercise(null); }}
        initial={editingExercise}
        onSave={handleSave}
        onDelete={requestDelete}
        loading={loading}
        allExercises={exercises}
        onMediaChange={fetchExercises}
        muscleGroups={muscleGroupNames}
      />
      <AlertDialog open={mediaBatchOpen} onOpenChange={setMediaBatchOpen}>
        <AlertDialogContent>
          <AlertDialogHeader>
            <AlertDialogTitle>Generar medios pendientes</AlertDialogTitle>
            <AlertDialogDescription>
              Se generará imagen y/o vídeo de técnica con IA para {pendingQueue.length} ejercicios de los filtros actuales
              ({pendingCounts.missingImage} sin imagen, {pendingCounts.missingVideo} sin vídeo y {pendingCounts.oldStyle} con
              estilo antiguo, que se regenerarán). El proceso puede tardar bastante y consume créditos de IA. Los recursos
              se guardan a medida que se completan: si se interrumpe o lo cancelas, podrás reanudarlo sin repetir los que ya estén listos.
            </AlertDialogDescription>
          </AlertDialogHeader>
          <AlertDialogFooter>
            <AlertDialogCancel>Ahora no</AlertDialogCancel>
            <AlertDialogAction
              disabled={pendingQueue.length === 0 || mediaBatch !== null}
              onClick={(event) => {
                event.preventDefault();
                void generatePendingMedia();
              }}
            >
              Generar
            </AlertDialogAction>
          </AlertDialogFooter>
        </AlertDialogContent>
      </AlertDialog>

      <AlertDialog open={deleteOpen} onOpenChange={setDeleteOpen}>
        <AlertDialogContent>
          <AlertDialogHeader>
            <AlertDialogTitle>Eliminar ejercicio</AlertDialogTitle>
            <AlertDialogDescription>
              Se eliminará {deleteTarget?.name} de la biblioteca, junto con su imagen y su vídeo guardados. Esta acción no se puede deshacer.
            </AlertDialogDescription>
          </AlertDialogHeader>
          <AlertDialogFooter>
            <AlertDialogCancel>Cancelar</AlertDialogCancel>
            <AlertDialogAction destructive onClick={() => { if (deleteTarget) void deleteExercise(deleteTarget.id); }}>
              Eliminar
            </AlertDialogAction>
          </AlertDialogFooter>
        </AlertDialogContent>
      </AlertDialog>

      {/* Borrado masivo */}
      <AlertDialog open={bulkDeleteOpen} onOpenChange={setBulkDeleteOpen}>
        <AlertDialogContent>
          <AlertDialogHeader>
            <AlertDialogTitle>
              {bulkDeleteAll
                ? `Eliminar ${filtered.length} ejercicio${filtered.length !== 1 ? "s" : ""}`
                : `Eliminar ${selected.size} ejercicio${selected.size !== 1 ? "s" : ""}`}
            </AlertDialogTitle>
            <AlertDialogDescription>
              {bulkDeleteAll
                ? `Se eliminarán los ${filtered.length} ejercicios visibles con los filtros actuales, incluidos sus medios. Esta acción no se puede deshacer.`
                : `Se eliminarán los ${selected.size} ejercicios seleccionados, incluidos sus medios. Esta acción no se puede deshacer.`}
            </AlertDialogDescription>
          </AlertDialogHeader>
          <AlertDialogFooter>
            <AlertDialogCancel disabled={bulkDeleting}>Cancelar</AlertDialogCancel>
            <AlertDialogAction
              destructive
              disabled={bulkDeleting}
              onClick={(e) => {
                e.preventDefault();
                const ids = bulkDeleteAll ? filtered.map((ex) => ex.id) : Array.from(selected);
                void bulkDeleteExercises(ids);
              }}
            >
              {bulkDeleting ? "Eliminando…" : "Eliminar"}
            </AlertDialogAction>
          </AlertDialogFooter>
        </AlertDialogContent>
      </AlertDialog>

      {/* Ver el vídeo de un ejercicio sin entrar a editarlo */}
      <ExercisePreviewSheet exercise={preview} onClose={() => setPreview(null)} />
    </div>
  );
};

export default ExerciseLibrary;
