import { useCallback, useEffect, useMemo, useState } from "react";
import { BookOpen, Check, ChevronDown, ChevronRight, Dumbbell, Search, Users } from "lucide-react";
import { toast } from "sonner";
import { Button } from "@/shared/components/ui/button";
import { Input } from "@/shared/components/ui/input";
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from "@/shared/components/ui/dialog";
import { supabase } from "@/shared/integrations/supabase/client";
import { hapticNotify, hapticSelection } from "@/shared/lib/native";
import { applyLibraryRoutine, fetchLibrary, saveLibrary, type LibraryRoutine } from "@/shared/lib/routineLibrary";
import type { DayPlan, GymExerciseEntry } from "@/shared/types/training";
import { ExerciseThumb } from "@/app/components/ExerciseMedia";
import { useExerciseImage } from "@/shared/lib/exerciseLightMedia";
import { COMMUNITY_ROUTINES } from "@/shared/lib/communityRoutines";
import { publishProblems } from "@/shared/lib/publishRules";
import { fetchRoutineLimits } from "@/shared/lib/routineRules";
import { twinRoutine } from "@/shared/lib/routineShares";
import { authorLine } from "@/shared/lib/communityPublishing";
import { cn } from "@/shared/lib/utils";
import { RoutineCover } from "@/app/components/session/SessionCover";

type Template = { id: string; name: string; description: string | null; days: DayPlan[]; cover_url?: string | null; author_name?: string | null };
type TemplateClient = {
  from: (table: "routine_templates") => {
    select: (columns: string) => {
      eq: (column: string, value: boolean) => {
        order: (column: string) => PromiseLike<{ data: Template[] | null; error: unknown }>;
      };
    };
  };
};
type LibraryClient = Parameters<typeof fetchLibrary>[0];
const templateDb = supabase as unknown as TemplateClient;
const libraryDb = supabase as unknown as LibraryClient;

/** Un ejercicio de la rutina con su figura; al tocarlo se abre su animación. */
const RoutineExercise = ({ exercise }: { exercise: GymExerciseEntry }) => {
  const [open, setOpen] = useState(false);
  const animation = useExerciseImage(exercise.name, exercise.image_url, true);
  return (
    <li>
      <button type="button" aria-expanded={open} onClick={() => { void hapticSelection(); setOpen((value) => !value); }} className="flex min-h-[62px] w-full items-center gap-3 py-2 text-left transition-opacity active:opacity-60">
        <ExerciseThumb name={exercise.name} image={exercise.image_url} muscleGroup={exercise.muscle_group} circular />
        <span className="min-w-0 flex-1"><span className="block type-headline">{exercise.name}</span><span className="block type-footnote tabular-nums text-muted-foreground">{exercise.series} {exercise.series === 1 ? "serie" : "series"} · {exercise.reps} reps</span></span>
        <ChevronDown className={cn("h-4 w-4 shrink-0 text-muted-foreground/60 transition-transform", open && "rotate-180")} aria-hidden="true" />
      </button>
      {open && animation && <img src={animation} alt={`Cómo se hace: ${exercise.name}`} className="mx-auto mb-3 h-56 w-full object-contain" />}
    </li>
  );
};

/** Comunidad de rutinas compartidas, con detalle real y acciones equivalentes al iPhone. */
const CommunityRoutines = ({ userId, own = [], onApplied, onSaved }: {
  userId: string;
  /** Tus rutinas: una igual no se guarda dos veces. */
  own?: LibraryRoutine[];
  onApplied: (plans: DayPlan[]) => void;
  onSaved?: () => void;
}) => {
  const [templates, setTemplates] = useState<Template[]>([]);
  const [loading, setLoading] = useState(true);
  const [query, setQuery] = useState("");
  const [selected, setSelected] = useState<Template | null>(null);
  const [busy, setBusy] = useState(false);
  const mine = selected ? twinRoutine(own, selected.days) : null;

  const loadTemplates = useCallback(async () => {
    // Manda la tabla (Admin → Rutinas); los programas de la casa solo cubren que no exista, esté vacía o falle la red.
    let plain: Template[] | null = null;
    const rules = fetchRoutineLimits().catch(() => null);
    for (const columns of ["id,name,description,days,cover_url,author_name", "id,name,description,days,cover_url", "id,name,description,days"]) {
      const { data, error } = await templateDb.from("routine_templates").select(columns).eq("is_public", true).order("name");
      if (!error) { plain = data; break; }
    }
    // Sin excepciones: lo que no cumple las reglas de Admin no sale, sea de quien sea.
    const now = await rules;
    setTemplates((plain?.length ? plain : COMMUNITY_ROUTINES).filter((item) => !now?.live || publishProblems(item.name, item.days, now.limits).length === 0));
    setLoading(false);
  }, []);
  useEffect(() => { void loadTemplates(); }, [loadTemplates]);

  const filtered = useMemo(() => {
    const term = query.trim().toLocaleLowerCase("es");
    return term ? templates.filter((item) => `${item.name} ${item.description ?? ""} ${item.author_name ?? ""}`.toLocaleLowerCase("es").includes(term)) : templates;
  }, [templates, query]);

  const asLibraryRoutine = (template: Template): LibraryRoutine => ({
    id: template.id,
    name: template.name,
    sessions: template.days.map((day) => ({ ...day, routine_id: template.id, routine_name: day.routine_name || template.name, custom: true })),
  });

  const apply = async () => {
    if (!selected) return;
    setBusy(true);
    const plans = await applyLibraryRoutine(libraryDb, userId, mine ?? asLibraryRoutine(selected));
    setBusy(false);
    if (!plans) { void hapticNotify("error"); toast.error("No se pudo aplicar. Tu plan no ha cambiado."); return; }
    void hapticNotify("success");
    toast.success(`«${selected.name}» está en tu semana`);
    onApplied(plans);
    setSelected(null);
  };

  const save = async () => {
    if (!selected || mine) return;
    setBusy(true);
    const library = await fetchLibrary(libraryDb, userId);
    if (!library.available) {
      setBusy(false);
      void hapticNotify("error");
      toast.error("La biblioteca de rutinas aún no está disponible.");
      return;
    }
    // La misma clave que al ponerla en tu semana: sigue siendo una sola tarjeta.
    const id = library.routines.some((routine) => routine.id === selected.id) ? crypto.randomUUID() : selected.id;
    const copy: LibraryRoutine = {
      ...asLibraryRoutine(selected), id,
      sessions: selected.days.map((day) => ({ ...day, ...(selected.cover_url ? { cover_url: selected.cover_url } : {}), routine_id: id, routine_name: day.routine_name || selected.name, custom: true })),
    };
    const ok = await saveLibrary(libraryDb, userId, [...library.routines, copy]);
    setBusy(false);
    if (!ok) { void hapticNotify("error"); toast.error("No se pudo guardar la rutina."); return; }
    void hapticNotify("success");
    toast.success(`«${selected.name}» está en Mis rutinas`);
    onSaved?.();
    setSelected(null);
  };

  return (
    <section className="space-y-5" aria-labelledby="community-routines-title">
      <h3 id="community-routines-title" className="sr-only">Comunidad</h3>
      <label className="relative !mt-0 block lg:max-w-[420px]">
        <Search className="pointer-events-none absolute left-4 top-1/2 h-4 w-4 -translate-y-1/2 text-muted-foreground" aria-hidden="true" />
        <Input value={query} onChange={(event) => setQuery(event.target.value)} placeholder="Buscar rutinas" aria-label="Buscar rutinas de la comunidad" className="pl-11" />
      </label>
      {loading ? <div role="status" className="rounded-card bg-card px-4 py-8 text-center type-subhead text-muted-foreground">Cargando rutinas…</div>
        : filtered.length === 0 ? <div className="rounded-card bg-card px-4 py-8 text-center"><Users className="mx-auto h-7 w-7 text-primary" aria-hidden="true" /><p className="mt-3 type-headline">{query ? "No hay resultados" : "Aún no hay rutinas compartidas"}</p><p className="mt-1 type-footnote text-muted-foreground">{query ? "Prueba con otro nombre." : "Las plantillas públicas aparecerán aquí."}</p></div>
        : <ul className="grid gap-3 lg:grid-cols-2 xl:grid-cols-3">
          {filtered.map((routine) => {
            const muscles = [...new Set(routine.days.map((day) => day.day_title?.trim()).filter(Boolean))].slice(0, 4).join(", ");
            return <li key={routine.id}>
              <button type="button" onClick={() => { void hapticSelection(); setSelected(routine); }} className="surface-card block w-full overflow-hidden text-left transition-opacity active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
                {routine.cover_url
                  ? <img src={routine.cover_url} alt="" loading="lazy" decoding="async" className="h-[128px] w-full object-cover" />
                  : <RoutineCover days={routine.days} className="h-[136px] w-full px-5 py-3" />}
                <span className="block p-4 pt-2.5"><span className="block type-title2">{routine.name}</span><span className="mt-0.5 block type-subhead text-muted-foreground">{routine.days.length} {routine.days.length === 1 ? "sesión" : "sesiones"}{muscles && ` · ${muscles}`}</span><span className="mt-1 block type-footnote text-muted-foreground">{authorLine(routine.author_name)}</span></span>
              </button>
            </li>;
          })}
        </ul>}
      <Dialog open={selected !== null} onOpenChange={(open) => { if (!open) setSelected(null); }}>
        {selected && <DialogContent className="max-h-[88dvh] overflow-y-auto sm:max-w-lg">
          <DialogHeader><DialogTitle>{selected.name}</DialogTitle><p className="type-subhead text-muted-foreground">{authorLine(selected.author_name)}</p><DialogDescription>{selected.description || "Revisa las sesiones y ejercicios de esta rutina."}</DialogDescription></DialogHeader>
          <div className="space-y-3">
            {selected.days.map((day, index) => <section key={`${day.day}-${index}`} className="rounded-card bg-card px-4 py-3">
              <div className="flex items-baseline justify-between gap-3"><h4 className="type-headline">{day.day_title || day.routine_name || day.day}</h4><span className="type-footnote text-muted-foreground">{day.day}</span></div>
              {day.muscle_focus && <p className="mt-1 type-footnote text-muted-foreground">{day.muscle_focus}</p>}
              <ul className="mt-2 divide-y divide-border">{(day.exercises ?? []).map((exercise, exerciseIndex) => <RoutineExercise key={`${exercise.exercise_id}-${exerciseIndex}`} exercise={exercise} />)}</ul>
            </section>)}
          </div>
          <div className="grid gap-2 sm:grid-cols-2"><Button type="button" disabled={busy} onClick={() => void apply()}><Check className="h-4 w-4" aria-hidden="true" />{busy ? "Guardando…" : "Poner en mi semana"}</Button><Button type="button" variant="secondary" disabled={busy || mine !== null} onClick={() => void save()}>{mine ? <Check className="h-4 w-4" aria-hidden="true" /> : <BookOpen className="h-4 w-4" aria-hidden="true" />}{mine ? "Ya está en Mis rutinas" : "Guardar en Mis rutinas"}</Button></div>
        </DialogContent>}
      </Dialog>
    </section>
  );
};

export default CommunityRoutines;
