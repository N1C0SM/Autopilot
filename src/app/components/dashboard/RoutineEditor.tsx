import { useEffect, useState, type ReactNode } from "react";
import { Plus, Trash2 } from "lucide-react";
import { Button } from "@/shared/components/ui/button";
import { hapticSelection, hapticTap } from "@/shared/lib/native";
import { rowKeys } from "@/shared/lib/planEditorValues";
import { exerciseCount } from "@/shared/lib/exerciseLibrary";
import { ROUTINE_KEYS } from "@/shared/lib/routineOrder";
import { SESSION_LIMIT_MESSAGE, type RoutineSessionDraft } from "@/shared/lib/customRoutines";
import type { DayPlan, GymExerciseEntry } from "@/shared/types/training";
import { cn } from "@/shared/lib/utils";
import ExercisePicker from "@/app/components/dashboard/ExercisePicker";
import ExerciseRowEditor from "@/app/components/dashboard/ExerciseRowEditor";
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
  onSave: (routine: { name: string; sessions: RoutineSessionDraft[] }) => Promise<boolean>;
}

type Draft = RoutineSessionDraft & { id: string };

const clone = (list: GymExerciseEntry[]) => JSON.parse(JSON.stringify(list)) as GymExerciseEntry[];
const LETTERS: Record<string, string> = { Lunes: "L", Martes: "M", "Miércoles": "X", Jueves: "J", Viernes: "V", "Sábado": "S", Domingo: "D" };
let seq = 0;
const newId = () => `s${++seq}`;

/**
 * «Nueva rutina» y «Editar rutina» (igual que `RoutineEditorView` en la app): el nombre como titular y
 * las sesiones de la semana, cada una en su tarjeta con su día (la tesela dorada, como Hoy), su título
 * y sus ejercicios con el editor compartido. Una sola acción dorada: «Guardar rutina».
 */
const RoutineEditor = ({ open, onOpenChange, routine, sessions: initial = [], takenDays = [], limitReached = false, extra, extraDirty = false, onSave }: Props) => {
  const editing = Boolean(routine);
  const [name, setName] = useState("");
  const [sessions, setSessions] = useState<Draft[]>([]);
  const [pickerFor, setPickerFor] = useState<string | null>(null);
  const [saving, setSaving] = useState(false);
  const [failed, setFailed] = useState(false);
  const [confirmDiscard, setConfirmDiscard] = useState(false);
  const [baseline, setBaseline] = useState("");

  // Se rellena al abrir (o al cambiar de rutina), no cada vez que el plan se recarga.
  const routineDay = routine?.day ?? null;
  useEffect(() => {
    if (!open) return;
    const source = routine ? (initial.length ? initial : [routine]) : [];
    const drafts = source.map((plan) => ({ id: newId(), day: plan.day, title: plan.day_title ?? "", exercises: clone(plan.exercises ?? []) }));
    setName(routine?.routine_name ?? "");
    setSessions(drafts);
    setBaseline(JSON.stringify({ n: (routine?.routine_name ?? "").trim(), s: drafts.map(({ id: _id, ...rest }) => rest) }));
    setFailed(false);
    setConfirmDiscard(false);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open, routineDay]);

  const snapshot = JSON.stringify({ n: name.trim(), s: sessions.map(({ id: _id, ...rest }) => rest) });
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
    setSaving(true);
    setFailed(false);
    const ok = await onSave({ name: name.trim(), sessions: sessions.map(({ id: _id, ...rest }) => rest) });
    setSaving(false);
    if (ok) { void hapticTap(); onOpenChange(false); } else setFailed(true);
  };

  const picking = sessions.find((s) => s.id === pickerFor);

  return (
    <ResponsiveSheet
      open={open}
      onOpenChange={(next) => { if (next) onOpenChange(true); else requestClose(); }}
      title={editing ? "Editar rutina" : "Nueva rutina"}
      description="Añade las sesiones de tu semana y los ejercicios de cada una."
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
      ) : (
        <div className="flex flex-col gap-2">
          {failed && <p role="alert" className="text-center type-footnote text-destructive">No se pudo guardar la rutina. Inténtalo de nuevo.</p>}
          <Button type="button" variant="hero" size="lg" className="min-h-12 w-full" disabled={!ready || saving} onClick={() => void save()}>
            {saving ? "Guardando…" : "Guardar rutina"}
          </Button>
          {exercises.length > 0 && (
            <p className="text-center type-footnote tabular-nums text-muted-foreground">
              {`${exerciseCount(exercises.length)} · ${sets} ${sets === 1 ? "serie" : "series"}`}
            </p>
          )}
        </div>
      )}
    >
      <div className="min-h-0 flex-1 space-y-5 overflow-y-auto overscroll-contain pb-2 pt-3">
        {blocked && (
          <p role="status" className="rounded-card bg-card px-4 py-3 type-subhead text-foreground">{SESSION_LIMIT_MESSAGE}.</p>
        )}
        <label className="block">
          <span className="sr-only">Nombre de la rutina</span>
          <input
            value={name}
            maxLength={60}
            placeholder="Nombre"
            autoComplete="off"
            onChange={(event) => setName(event.target.value)}
            className={`w-full border-0 border-b bg-transparent pb-2 type-title1 outline-none placeholder:text-muted-foreground/50 ${name.trim() ? "border-primary" : "border-border"}`}
          />
        </label>
        {extra?.(name)}

        {sessions.map((session, index) => {
          const used = usedDays(session.id);
          return (
            <section key={session.id} aria-label={`Sesión ${index + 1}`} className="surface-card space-y-3.5 rounded-card p-4">
              <div className="flex items-center justify-between">
                <p className="type-title3">Sesión {index + 1}</p>
                <button
                  type="button"
                  aria-label={`Quitar sesión ${index + 1}`}
                  onClick={() => { void hapticTap(); setSessions((current) => current.filter((s) => s.id !== session.id)); }}
                  className="flex h-8 w-11 items-center justify-center text-muted-foreground transition-opacity active:opacity-60"
                >
                  <Trash2 className="h-4 w-4" aria-hidden="true" />
                </button>
              </div>
              {/* El día como la semana de Hoy: el elegido, en blanco sobre negro. */}
              <div role="radiogroup" aria-label="Día de la sesión" className="grid grid-cols-7 gap-1">
                {ROUTINE_KEYS.map((d) => {
                  const on = session.day === d;
                  const taken = !on && used.includes(d);
                  return (
                    <button
                      key={d}
                      type="button"
                      role="radio"
                      aria-checked={on}
                      aria-label={d}
                      disabled={taken}
                      onClick={() => { void hapticSelection(); update(session.id, { day: d }); }}
                      className={cn("flex h-11 items-center justify-center rounded-full type-figure text-[18px] transition-colors",
                        on ? "bg-foreground text-background" : taken ? "text-muted-foreground/40" : "text-foreground")}
                    >
                      {LETTERS[d]}
                    </button>
                  );
                })}
              </div>
              <label className="block">
                <span className="sr-only">Título de la sesión {index + 1}</span>
                <input
                  value={session.title}
                  maxLength={40}
                  placeholder="Título (ej. Empuje)"
                  autoComplete="off"
                  onChange={(event) => update(session.id, { title: event.target.value })}
                  className="h-11 w-full border-0 border-b border-border bg-transparent type-headline outline-none placeholder:text-muted-foreground"
                />
              </label>
              {session.exercises.length > 0 && (
                <ul>
                  {session.exercises.map((exercise, i) => (
                    <ExerciseRowEditor
                      key={rowKeys(session.exercises)[i]}
                      ex={exercise}
                      index={i}
                      total={session.exercises.length}
                      onChange={(next) => updateList(session.id, (list) => list.map((item, k) => (k === i ? next : item)))}
                      onMove={(dir) => updateList(session.id, (list) => {
                        const next = [...list]; const j = i + dir;
                        if (j < 0 || j >= next.length) return list;
                        [next[i], next[j]] = [next[j], next[i]];
                        return next;
                      })}
                      onRemove={() => updateList(session.id, (list) => list.filter((_, k) => k !== i))}
                    />
                  ))}
                </ul>
              )}
              <button type="button" className="flex min-h-12 w-full items-center gap-2 type-subhead font-semibold text-primary transition-opacity active:opacity-60" onClick={() => { void hapticSelection(); setPickerFor(session.id); }}>
                <Plus aria-hidden="true" className="h-5 w-5" /> Añadir ejercicio
              </button>
            </section>
          );
        })}

        <button
          type="button"
          disabled={!nextDay}
          onClick={() => { if (!nextDay) return; void hapticTap(); setSessions((current) => [...current, { id: newId(), day: nextDay, title: "", exercises: [] }]); }}
          className="flex h-[46px] w-full items-center justify-center gap-2 rounded-[14px] bg-secondary type-headline text-primary transition-opacity active:opacity-70 disabled:opacity-40"
        >
          <Plus aria-hidden="true" className="h-5 w-5" /> {sessions.length === 0 ? "Añadir la primera sesión" : "Añadir sesión"}
        </button>
      </div>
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
