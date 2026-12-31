import { useEffect, useRef, useState, type ReactNode } from "react";
import { ChevronLeft, Image as ImageIcon, Plus } from "lucide-react";
import { toast } from "sonner";
import { Button } from "@/shared/components/ui/button";
import { hapticSelection, hapticTap } from "@/shared/lib/native";
import { exerciseCount } from "@/shared/lib/exerciseLibrary";
import { ROUTINE_KEYS } from "@/shared/lib/routineOrder";
import { SESSION_LIMIT_MESSAGE, type RoutineSessionDraft } from "@/shared/lib/customRoutines";
import type { DayPlan, GymExerciseEntry } from "@/shared/types/training";
import { cn } from "@/shared/lib/utils";
import { RoutinePhoto, SessionLine } from "@/app/components/session/SessionCover";
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuTrigger } from "@/shared/components/ui/dropdown-menu";
import ExercisePicker from "@/app/components/dashboard/ExercisePicker";
import SessionExercises from "@/app/components/dashboard/SessionExercises";
import ResponsiveSheet from "@/app/components/dashboard/ResponsiveSheet";

interface Props {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  /** Una sesión de la rutina que se edita; sin ella, «Nueva rutina». */
  routine?: DayPlan | null;
  /** Todas las sesiones de esa rutina (mismo `routine_id` o nombre), en orden. */
  sessions?: DayPlan[];
  /** Días ya ocupados por otras sesiones del plan (no de esta rutina). */
  takenDays?: string[];
  /** Ya hay siete sesiones: una rutina nueva no cabe (se dice arriba y «Guardar» no se activa). */
  limitReached?: boolean;
  /** Admin → Rutinas: portada y descripción, encima de las sesiones; `extraDirty` avisa de que han cambiado. */
  extra?: (name: string) => ReactNode;
  extraDirty?: boolean;
  /** Guarda nombre y sesiones; devuelve false si no se pudo (el editor sigue abierto). */
  /** Ya hay otra igual en tus rutinas: lo que se dice en vez de guardarla. */
  problem?: (sessions: RoutineSessionDraft[]) => string | null;
  onSave: (routine: { name: string; sessions: RoutineSessionDraft[]; cover: string | null }) => Promise<boolean>;
  /** Sube la foto de portada y devuelve su dirección (null si no se pudo). */
  onUploadCover?: (file: File) => Promise<string | null>;
}

type Draft = RoutineSessionDraft & { id: string };

const clone = (list: GymExerciseEntry[]) => JSON.parse(JSON.stringify(list)) as GymExerciseEntry[];
const LETTERS: Record<string, string> = { Lunes: "L", Martes: "M", "Miércoles": "X", Jueves: "J", Viernes: "V", "Sábado": "S", Domingo: "D" };
let seq = 0;
const newId = () => `s${++seq}`;

/**
 * «Nueva rutina» y «Editar rutina» (igual que `RoutineEditorView` en la app): la portada (tu foto
 * o las figuras), el nombre y una fila por sesión, como las rutinas de Comunidad; dentro de cada una, sus
 * ejercicios como en el entreno activo (`SessionExercises`).
 * Una rutina nueva ya trae su primera sesión: lo primero es elegir ejercicios.
 */
const RoutineEditor = ({ open, onOpenChange, routine, sessions: initial = [], takenDays = [], limitReached = false, extra, extraDirty = false, problem, onSave, onUploadCover }: Props) => {
  const editing = Boolean(routine);
  const [name, setName] = useState("");
  const [sessions, setSessions] = useState<Draft[]>([]);
  const [cover, setCover] = useState<string | null>(null);
  const [uploading, setUploading] = useState(false);
  /** La sesión abierta (se entra desde su fila). */
  const [openId, setOpenId] = useState<string | null>(null);
  const fileRef = useRef<HTMLInputElement>(null);
  const [pickerFor, setPickerFor] = useState<string | null>(null);
  const [saving, setSaving] = useState(false);
  const [failed, setFailed] = useState<string | null>(null);
  const [confirmDiscard, setConfirmDiscard] = useState(false);
  const [baseline, setBaseline] = useState("");

  // Se rellena al abrir (o al cambiar de rutina), no cada vez que el plan se recarga.
  const routineDay = routine?.day ?? null;
  useEffect(() => {
    if (!open) return;
    const source = routine ? (initial.length ? initial : [routine]) : [];
    const drafts = source.map((plan) => ({ id: newId(), day: plan.day, title: plan.day_title ?? "", exercises: clone(plan.exercises ?? []) }));
    if (!routine) {
      const free = ROUTINE_KEYS.find((d) => !takenDays.includes(d));
      if (free) drafts.push({ id: newId(), day: free, title: "", exercises: [] });
    }
    setName(routine?.routine_name ?? "");
    setSessions(drafts);
    setCover(routine?.cover_url ?? null);
    setOpenId(null);
    setBaseline(JSON.stringify({ c: routine?.cover_url ?? null, n: (routine?.routine_name ?? "").trim(), s: drafts.map(({ id: _id, ...rest }) => rest) }));
    setFailed(null);
    setConfirmDiscard(false);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open, routineDay]);

  const snapshot = JSON.stringify({ c: cover, n: name.trim(), s: sessions.map(({ id: _id, ...rest }) => rest) });
  const blocked = !editing && limitReached;
  const dirty = snapshot !== baseline || extraDirty;
  const exercises = sessions.flatMap((session) => session.exercises);
  const ready = name.trim().length > 0 && sessions.length > 0 && sessions.every((s) => s.exercises.length > 0) && dirty && !blocked;
  const sets = exercises.reduce((total, exercise) => total + (Number(exercise.series) || 0), 0);
  const usedDays = (except: string) => [...takenDays, ...sessions.filter((s) => s.id !== except).map((s) => s.day)];
  const nextDay = ROUTINE_KEYS.find((d) => !usedDays("").includes(d)) ?? null;

  const update = (id: string, patch: Partial<Draft>) => setSessions((current) => current.map((s) => (s.id === id ? { ...s, ...patch } : s)));
  const updateList = (id: string, fn: (list: GymExerciseEntry[]) => GymExerciseEntry[]) =>
    setSessions((current) => current.map((s) => (s.id === id ? { ...s, exercises: fn(s.exercises) } : s)));

  const requestClose = () => {
    if (dirty && exercises.length > 0) { setConfirmDiscard(true); return; }
    onOpenChange(false);
  };

  const save = async () => {
    if (!ready || saving) return;
    const drafts = sessions.map(({ id: _id, ...rest }) => rest);
    const wrong = problem?.(drafts) ?? null;
    setFailed(wrong);
    if (wrong) return;
    setSaving(true);
    const ok = await onSave({ name: name.trim(), cover, sessions: drafts });
    setSaving(false);
    if (ok) { void hapticTap(); onOpenChange(false); } else setFailed("No se pudo guardar la rutina. Inténtalo de nuevo.");
  };

  const picking = sessions.find((s) => s.id === pickerFor);
  const openIndex = sessions.findIndex((s) => s.id === openId);
  const session = openIndex >= 0 ? sessions[openIndex] : null;
  const sessionTitle = (item: Draft, index: number) => item.title.trim() || `Sesión ${index + 1}`;
  /** «4 ejercicios · 12 series», o lo que falta por hacer. */
  const sessionLine = (item: Draft) => {
    if (item.exercises.length === 0) return "Añade sus ejercicios";
    const count = item.exercises.reduce((total, exercise) => total + (Number(exercise.series) || 0), 0);
    return `${exerciseCount(item.exercises.length)} · ${count} ${count === 1 ? "serie" : "series"}`;
  };
  /** Una sesión nueva se abre sola: lo siguiente es ponerle nombre y ejercicios. */
  const addSession = () => {
    if (!nextDay) return;
    void hapticTap();
    const id = newId();
    setSessions((current) => [...current, { id, day: nextDay, title: "", exercises: [] }]);
    setOpenId(id);
  };
  const pickCover = async (file: File | undefined) => {
    if (!file || !onUploadCover) return;
    setUploading(true);
    const url = await onUploadCover(file);
    setUploading(false);
    if (url) setCover(url); else toast.error("No se pudo subir la foto. Inténtalo de nuevo.");
  };
  const pill = "absolute bottom-2.5 right-2.5 flex h-9 items-center before:absolute before:-inset-1 before:content-[''] gap-1.5 rounded-[12px] bg-background px-3.5 type-subhead font-semibold text-foreground transition-opacity active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-60";

  return (
    <ResponsiveSheet
      open={open}
      onOpenChange={(next) => { if (next) onOpenChange(true); else requestClose(); }}
      title={session ? `Sesión ${openIndex + 1}` : editing ? "Editar rutina" : "Nueva rutina"}
      desktopClassName="sm:max-w-2xl"
      footer={confirmDiscard ? (
        <div role="alert" aria-live="assertive">
          <p className="mb-2 text-center type-footnote text-muted-foreground">Tienes cambios sin guardar en esta rutina.</p>
          <div className="flex flex-col-reverse gap-1 md:flex-row md:items-center md:justify-end md:gap-2">
            <Button type="button" variant="ghost" className="min-h-11" onClick={() => setConfirmDiscard(false)}>Seguir editando</Button>
            <Button type="button" variant="destructive" className="min-h-11" onClick={() => { setConfirmDiscard(false); onOpenChange(false); }}>
              Descartar cambios
            </Button>
          </div>
        </div>
      ) : session ? (
        <Button type="button" size="lg" className="min-h-12 w-full" onClick={() => { void hapticTap(); setOpenId(null); }}>Listo</Button>
      ) : (
        <div className="flex flex-col gap-2">
          {failed && <p role="alert" className="text-center type-footnote text-destructive">{failed}</p>}
          <Button type="button" variant="hero" size="lg" className="min-h-12 w-full" disabled={!ready || saving} onClick={() => void save()}>
            {saving ? "Guardando…" : "Guardar rutina"}
          </Button>
        </div>
      )}
    >
      {session ? (
        <div key={session.id} className="-mx-4 min-h-0 flex-1 space-y-5 overflow-y-auto overscroll-contain px-4 pb-4">
          <button type="button" onClick={() => { void hapticTap(); setOpenId(null); }} className="-ml-1.5 flex min-h-11 items-center gap-0.5 type-subhead font-semibold text-muted-foreground transition-opacity active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
            <ChevronLeft className="h-5 w-5" aria-hidden="true" />{name.trim() || (editing ? "Editar rutina" : "Nueva rutina")}
          </button>
          <label className="!mt-1 block">
            <span className="sr-only">Nombre de la sesión {openIndex + 1}</span>
            <input value={session.title} maxLength={40} placeholder="Push, Pull, Pierna…" autoComplete="off"
              onChange={(event) => update(session.id, { title: event.target.value })}
              className="h-12 w-full rounded-[14px] border-0 bg-card px-4 type-headline outline-none placeholder:text-muted-foreground" />
          </label>
          <SessionExercises exercises={session.exercises} onChange={(fn) => updateList(session.id, fn)} onAdd={() => setPickerFor(session.id)} />
          <div>
            <p className="type-headline">Día</p>
            <div role="radiogroup" aria-label="Día de la sesión" className="mt-2 grid grid-cols-7 gap-1">
              {ROUTINE_KEYS.map((d) => {
                const on = session.day === d;
                const taken = !on && usedDays(session.id).includes(d);
                return (
                  <button key={d} type="button" role="radio" aria-checked={on} aria-label={d} disabled={taken}
                    onClick={() => { void hapticSelection(); update(session.id, { day: d }); }}
                    className={cn("flex h-11 items-center justify-center rounded-[12px] type-subhead font-semibold transition-colors",
                      on ? "bg-accent text-foreground" : taken ? "text-muted-foreground/35" : "text-muted-foreground")}>
                    {LETTERS[d]}
                  </button>
                );
              })}
            </div>
          </div>
          {sessions.length > 1 && (
            <Button type="button" variant="plain" className="h-12 w-full text-destructive" onClick={() => { void hapticTap(); setOpenId(null); setSessions((current) => current.filter((s) => s.id !== session.id)); }}>
              Quitar sesión
            </Button>
          )}
        </div>
      ) : (
      <div className="-mx-4 min-h-0 flex-1 space-y-5 overflow-y-auto overscroll-contain px-4 pb-2 pt-3">
        {blocked && (
          <p role="status" className="rounded-card bg-card px-4 py-3 type-subhead text-foreground">{SESSION_LIMIT_MESSAGE}.</p>
        )}
        {/* La portada, como en Comunidad: tu foto o, sin ella, las figuras de sus sesiones. */}
        {!extra && (
          <div className="relative overflow-hidden rounded-card">
            <RoutinePhoto url={cover} days={sessions} className="h-[160px]" />
            {onUploadCover && (cover ? (
              <DropdownMenu>
                <DropdownMenuTrigger disabled={uploading} className={pill}><ImageIcon className="h-4 w-4" aria-hidden="true" />{uploading ? "Subiendo…" : "Cambiar foto"}</DropdownMenuTrigger>
                <DropdownMenuContent align="end">
                  <DropdownMenuItem onSelect={() => fileRef.current?.click()}>Elegir otra foto</DropdownMenuItem>
                  <DropdownMenuItem className="text-destructive focus:text-destructive" onSelect={() => { void hapticSelection(); setCover(null); }}>Quitar la foto</DropdownMenuItem>
                </DropdownMenuContent>
              </DropdownMenu>
            ) : (
              <button type="button" disabled={uploading} onClick={() => { void hapticSelection(); fileRef.current?.click(); }} className={pill}>
                <ImageIcon className="h-4 w-4" aria-hidden="true" />{uploading ? "Subiendo…" : "Poner foto"}
              </button>
            ))}
            <input ref={fileRef} type="file" accept="image/*" aria-label="Foto de portada" className="hidden" onChange={(event) => { void pickCover(event.target.files?.[0]); event.target.value = ""; }} />
          </div>
        )}
        <div>
          <label className="block">
            <span className="sr-only">Nombre de la rutina</span>
            <input
              value={name}
              maxLength={60}
              placeholder="Nombre de la rutina"
              autoComplete="off"
              onChange={(event) => setName(event.target.value)}
              className="w-full border-0 bg-transparent type-title1 outline-none placeholder:text-muted-foreground/60"
            />
          </label>
          {exercises.length > 0 && (
            <p className="mt-1 type-subhead tabular-nums text-muted-foreground">
              {`${sessions.length} ${sessions.length === 1 ? "sesión" : "sesiones"} · ${exerciseCount(exercises.length)} · ${sets} ${sets === 1 ? "serie" : "series"}`}
            </p>
          )}
        </div>
        {extra?.(name)}

        {/* Una fila por sesión; al tocarla se entra a sus ejercicios. */}
        <div className="surface-card overflow-hidden">
          <ul>
            {sessions.map((item, index) => (
              <SessionLine key={item.id} name={sessionTitle(item, index)} line={sessionLine(item)} exercises={item.exercises.map((exercise) => exercise.name)}
                onOpen={() => { void hapticSelection(); setOpenId(item.id); }} />
            ))}
          </ul>
          {nextDay && (
            <button type="button" onClick={addSession}
              className={cn("flex min-h-14 w-full items-center justify-center gap-2 type-headline transition-opacity active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-ring", sessions.length > 0 && "sep-t")}>
              <Plus className="h-5 w-5" aria-hidden="true" /> {sessions.length ? "Añadir otra sesión" : "Añadir la primera sesión"}
            </button>
          )}
        </div>
      </div>
      )}
      <ExercisePicker
        open={pickerFor !== null}
        onOpenChange={(next) => { if (!next) setPickerFor(null); }}
        existing={picking?.exercises.map((exercise) => exercise.name) ?? []}
        onPick={(entries) => { if (pickerFor) updateList(pickerFor, (list) => [...list, ...entries]); }}
      />
    </ResponsiveSheet>
  );
};

export default RoutineEditor;
