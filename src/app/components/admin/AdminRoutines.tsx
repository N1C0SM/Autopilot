import { useCallback, useEffect, useRef, useState } from "react";
import { Dumbbell, ImagePlus, MoreHorizontal, Sparkles, X } from "lucide-react";
import { toast } from "sonner";
import { Button } from "@/shared/components/ui/button";
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuTrigger } from "@/shared/components/ui/dropdown-menu";
import { AlertDialog, AlertDialogAction, AlertDialogCancel, AlertDialogContent, AlertDialogDescription, AlertDialogFooter, AlertDialogHeader, AlertDialogTitle } from "@/shared/components/ui/alert-dialog";
import { Textarea } from "@/shared/components/ui/textarea";
import { supabase } from "@/shared/integrations/supabase/client";
import { hapticNotify, hapticTap } from "@/shared/lib/native";
import { figureImage } from "@/shared/lib/bundledFigure";
import { useLightMedia } from "@/shared/lib/exerciseLightMedia";
import { COMMUNITY_ROUTINES, withoutAnimation, type CommunityRoutine } from "@/shared/lib/communityRoutines";
import { limitsLine, publishProblems, REVIEW_REASONS } from "@/shared/lib/publishRules";
import { useRoutineLimits } from "@/shared/lib/routineRules";
import RoutineEditor from "@/app/components/dashboard/RoutineEditor";
import type { RoutineSessionDraft } from "@/shared/lib/customRoutines";
import type { DayPlan } from "@/shared/types/training";

type Template = CommunityRoutine & { cover_url: string | null; is_public: boolean; author_name?: string | null; in_review?: boolean };
type Result = PromiseLike<{ data: Template[] | null; error: unknown }>;
/** La tabla aún no está en los tipos generados. */
const db = supabase as unknown as {
  from: (table: "routine_templates") => {
    select: (columns: string) => { order: (column: string) => Result };
    upsert: (row: Template | Template[]) => PromiseLike<{ error: unknown }>;
    delete: () => { eq: (column: string, value: string) => PromiseLike<{ error: unknown }> };
  };
};
const BASE = "id,name,description,days,cover_url,is_public";
const COLUMNS = `${BASE},author_name,in_review`;
const blank = (): Template => ({ id: crypto.randomUUID(), name: "", description: null, days: [], cover_url: null, is_public: false });
const plural = (n: number, one: string, many: string) => `${n} ${n === 1 ? one : many}`;

/**
 * Admin → Rutinas (`AdminRoutinesView` en la app): crear, editar (nombre, foto propia o con IA, descripción y ejercicios),
 * publicar en Comunidad o dejar en borrador. Con algún ejercicio sin animación se queda en borrador hasta que la tenga.
 */
const AdminRoutines = () => {
  const { map } = useLightMedia();
  const limits = useRoutineLimits();
  /** Todo lo que impide que salga en Comunidad: las reglas y las animaciones que faltan. */
  const blockers = (name: string, days: DayPlan[]) => {
    const missing = withoutAnimation(days, map);
    return [...publishProblems(name, days, limits), ...(missing.length ? [`Sin animación: ${missing.join(", ")}.`] : [])];
  };
  const [items, setItems] = useState<Template[] | null>(null);
  const [failed, setFailed] = useState(false);
  const [editing, setEditing] = useState<Template | null>(null);
  const [cover, setCover] = useState<string | null>(null);
  const [about, setAbout] = useState("");
  const [busy, setBusy] = useState(false);
  const [deleting, setDeleting] = useState<Template | null>(null);
  /** La que se acepta o se rechaza, con lo que se le escribe a quien la envió. */
  const [review, setReview] = useState<{ item: Template; accept: boolean } | null>(null);
  const [note, setNote] = useState("");
  const [answering, setAnswering] = useState(false);
  const fileRef = useRef<HTMLInputElement>(null);

  const load = useCallback(async () => {
    let { data, error } = await db.from("routine_templates").select(COLUMNS).order("name");
    // Sin la columna del autor todavía, como antes.
    if (error) ({ data, error } = await db.from("routine_templates").select(BASE).order("name"));
    // Vacía: se guardan las de Autopilot para poder editarlas.
    if (!error && data?.length === 0) {
      await db.from("routine_templates").upsert(COMMUNITY_ROUTINES.map((routine) => ({ ...routine, cover_url: null, is_public: true })));
      ({ data, error } = await db.from("routine_templates").select(COLUMNS).order("name"));
    }
    setFailed(Boolean(error));
    if (!error) setItems(data ?? []);
  }, []);
  useEffect(() => { void load(); }, [load]);

  const open = (item: Template) => { void hapticTap(); setCover(item.cover_url); setAbout(item.description ?? ""); setEditing(item); };

  const store = async (item: Template, done: string) => {
    const { error } = await db.from("routine_templates").upsert(item);
    if (error) { void hapticNotify("error"); toast.error("No se pudo guardar. Inténtalo de nuevo."); return false; }
    void hapticNotify("success");
    toast.success(done);
    await load();
    return true;
  };

  const save = async ({ name, sessions }: { name: string; sessions: RoutineSessionDraft[] }) => {
    if (!editing) return false;
    const days = sessions.map((session) => ({
      day: session.day, type: "gimnasio", routine_name: name, day_title: session.title || null, custom: true, exercises: session.exercises,
      muscle_focus: [...new Set(session.exercises.map((exercise) => exercise.muscle_group).filter(Boolean))].join(", "),
    }) as unknown as DayPlan);
    const wrong = blockers(name, days);
    return store({ ...editing, name, days, description: about.trim() || null, cover_url: cover, is_public: editing.is_public && wrong.length === 0 },
      wrong.length ? `Guardada en borrador. ${wrong.join(" ")}` : `«${name}» guardada`);
  };

  const upload = async (file: File | undefined) => {
    if (!file || !editing) return;
    setBusy(true);
    const path = `routine-covers/${editing.id}-${Date.now()}.${file.name.split(".").pop() || "jpg"}`;
    const { error } = await supabase.storage.from("site-assets").upload(path, file, { contentType: file.type });
    setBusy(false);
    if (error) { toast.error("No se pudo subir la foto."); return; }
    setCover(supabase.storage.from("site-assets").getPublicUrl(path).data.publicUrl);
  };

  const generate = async (name: string) => {
    setBusy(true);
    const { data } = await supabase.functions.invoke("session-cover", { body: { routine: name, custom: true } });
    setBusy(false);
    if (typeof data?.url === "string") { setCover(data.url); return; }
    toast.error(data?.unavailable === "no_ai_credits" ? "No quedan créditos de IA. Sube una foto." : "No se pudo generar la portada.");
  };

  const answer = async () => {
    if (!review) return;
    setAnswering(true);
    const { error } = await (supabase.rpc.bind(supabase) as unknown as (fn: string, args: object) => PromiseLike<{ error: unknown }>)(
      "review_routine", { _id: review.item.id, _accept: review.accept, _note: note.trim() || null });
    setAnswering(false);
    if (error) { void hapticNotify("error"); toast.error("No se pudo enviar. Inténtalo de nuevo."); return; }
    void hapticNotify("success");
    toast.success(review.accept ? `«${review.item.name}» ya está en Comunidad` : `«${review.item.name}» rechazada. Le hemos dicho por qué.`);
    setReview(null);
    await load();
  };
  const startReview = (item: Template, accept: boolean) => { void hapticTap(); setNote(""); setReview({ item, accept }); };

  const row = (item: Template) => {
    const wrong = blockers(item.name, item.days);
    const count = item.days.reduce((total, day) => total + (day.exercises?.length ?? 0), 0);
    const figure = item.days.flatMap((day) => day.exercises ?? []).map((exercise) => figureImage(exercise.name, true, false)).find(Boolean);
    return (
      <li key={item.id} className="flex items-center gap-3 py-3 pl-4 pr-2">
        <button type="button" onClick={() => open(item)} className="flex min-w-0 flex-1 items-center gap-3 text-left transition-opacity active:opacity-60">
          {item.cover_url
            ? <img src={item.cover_url} alt="" className="h-12 w-12 shrink-0 rounded-[10px] object-cover" />
            : figure
              ? <span className="tone-beige grid h-12 w-12 shrink-0 place-items-center overflow-hidden rounded-[10px]"><img src={figure} alt="" loading="lazy" className="h-[88%] w-[88%] object-contain" /></span>
              : <span className="grid h-12 w-12 shrink-0 place-items-center rounded-[10px] bg-secondary"><Dumbbell className="h-5 w-5" aria-hidden="true" /></span>}
          <span className="min-w-0 flex-1">
            <span className="block type-headline">{item.name}</span>
            <span className="block type-footnote tabular-nums text-muted-foreground">{plural(item.days.length, "sesión", "sesiones")} · {plural(count, "ejercicio", "ejercicios")}</span>
            {item.author_name && <span className="block type-footnote text-muted-foreground">Por {item.author_name}</span>}
            {item.is_public && wrong.length > 0 && <span className="block type-footnote font-semibold text-destructive">No sale en Comunidad hasta arreglarla.</span>}
            {wrong.map((doubt) => <span key={doubt} className="block type-footnote text-destructive">{doubt}</span>)}
          </span>
        </button>
        <DropdownMenu>
          <DropdownMenuTrigger asChild><Button type="button" variant="ghost" size="icon" className="h-11 w-11" aria-label={`Opciones de ${item.name}`}><MoreHorizontal className="h-5 w-5" /></Button></DropdownMenuTrigger>
          <DropdownMenuContent align="end">
            <DropdownMenuItem onSelect={() => open(item)}>Editar</DropdownMenuItem>
            {item.in_review ? <>
              <DropdownMenuItem disabled={wrong.length > 0} onSelect={() => startReview(item, true)}>Aceptar</DropdownMenuItem>
              <DropdownMenuItem onSelect={() => startReview(item, false)}>Rechazar</DropdownMenuItem>
            </> : item.is_public
              ? <DropdownMenuItem onSelect={() => void store({ ...item, is_public: false }, `«${item.name}» ha pasado a borrador`)}>Pasar a borrador</DropdownMenuItem>
              : <DropdownMenuItem disabled={wrong.length > 0} onSelect={() => void store({ ...item, is_public: true }, `«${item.name}» ya está en Comunidad`)}>Publicar en Comunidad</DropdownMenuItem>}
            <DropdownMenuItem className="text-destructive" onSelect={() => setDeleting(item)}>Eliminar</DropdownMenuItem>
          </DropdownMenuContent>
        </DropdownMenu>
      </li>
    );
  };

  const group = (title: string, list: Template[], empty: string) => (
    <section className="space-y-3">
      <h2 className="type-title3">{title} <span className="type-subhead tabular-nums text-muted-foreground">{list.length}</span></h2>
      {list.length ? <ul className="divide-y divide-border rounded-card bg-card">{list.map(row)}</ul> : <p className="rounded-card bg-card p-4 type-subhead text-muted-foreground">{empty}</p>}
    </section>
  );

  return (
    <div className="mx-auto max-w-[680px] space-y-6 lg:mx-0">
      <div className="space-y-3">
        <p className="type-subhead text-muted-foreground">Las rutinas de Comunidad. En borrador solo las ves tú; para publicar una, tuya o de cualquiera, tiene que cumplir tus reglas.</p>
        <p className="type-footnote text-muted-foreground">{limitsLine(limits)} Un nombre que encaje con sus ejercicios y todos con animación.</p>
        <Button type="button" variant="hero" disabled={!items} onClick={() => open(blank())}>Nueva rutina</Button>
      </div>
      {failed
        ? <div role="alert" className="rounded-card bg-card p-4"><p className="type-subhead text-muted-foreground">No se pudieron cargar las rutinas.</p><Button type="button" variant="secondary" className="mt-3" onClick={() => void load()}>Reintentar</Button></div>
        : !items ? <p role="status" className="type-subhead text-muted-foreground">Cargando las rutinas…</p>
        : <>{items.some((item) => item.in_review) && group("Por revisar", items.filter((item) => item.in_review), "")}{group("Publicadas", items.filter((item) => item.is_public), "Ninguna publicada todavía.")}{group("Borradores", items.filter((item) => !item.is_public && !item.in_review), "Sin borradores.")}</>}

      <RoutineEditor
        key={editing?.id ?? "none"}
        open={editing !== null}
        onOpenChange={(next) => { if (!next) setEditing(null); }}
        routine={editing?.days[0] ? { ...editing.days[0], routine_name: editing.name } : null}
        sessions={editing?.days}
        extraDirty={editing !== null && (cover !== editing.cover_url || about.trim() !== (editing.description ?? ""))}
        extra={(name) => (
          <div className="space-y-4">
            <div className="relative h-[190px] overflow-hidden rounded-[28px] bg-secondary">
              {cover && <img src={cover} alt="Portada de la rutina" className="h-full w-full object-cover" />}
              <div className="absolute inset-x-0 bottom-0 flex flex-wrap gap-2 bg-gradient-to-t from-black/75 to-transparent p-3.5">
                <Button type="button" size="sm" variant="secondary" disabled={busy} onClick={() => fileRef.current?.click()}><ImagePlus className="h-4 w-4" aria-hidden="true" />Elegir foto</Button>
                <Button type="button" size="sm" variant="secondary" disabled={busy || name.trim().length < 2} onClick={() => void generate(name.trim())}><Sparkles className="h-4 w-4" aria-hidden="true" />{busy ? "Un momento…" : "Generar con IA"}</Button>
                {cover && <Button type="button" size="sm" variant="secondary" aria-label="Quitar portada" onClick={() => setCover(null)}><X className="h-4 w-4" /></Button>}
              </div>
              <input ref={fileRef} type="file" accept="image/*" className="hidden" onChange={(event) => { void upload(event.target.files?.[0]); event.target.value = ""; }} />
            </div>
            <Textarea value={about} maxLength={240} rows={2} aria-label="Descripción" placeholder="Descripción (opcional): para quién es y qué se trabaja" onChange={(event) => setAbout(event.target.value)} />
          </div>
        )}
        onSave={save}
      />

      <AlertDialog open={review !== null} onOpenChange={(next) => { if (!next) setReview(null); }}>
        <AlertDialogContent>
          <AlertDialogHeader>
            <AlertDialogTitle>{`${review?.accept ? "Aceptar" : "Rechazar"} «${review?.item.name ?? ""}»`}</AlertDialogTitle>
            <AlertDialogDescription>{review?.accept ? "Sale en Comunidad y le llega un aviso. Si quieres, dile algo." : "Le llega un aviso con lo que escribas, para que pueda arreglarla."}</AlertDialogDescription>
          </AlertDialogHeader>
          {!review?.accept && <div className="flex flex-wrap gap-2">{REVIEW_REASONS.map((reason) => (
            <button key={reason} type="button" onClick={() => setNote((text) => (text.includes(reason) ? text : `${text.trim()} ${reason}`.trim()))} className="min-h-11 rounded-[14px] bg-secondary px-3 text-left type-footnote transition-opacity active:opacity-60">{reason}</button>
          ))}</div>}
          <Textarea value={note} maxLength={400} rows={3} aria-label="Qué le dices" placeholder={review?.accept ? "Qué te ha gustado (opcional)" : "Por qué no se publica"} onChange={(event) => setNote(event.target.value)} />
          <AlertDialogFooter>
            <AlertDialogCancel>Cancelar</AlertDialogCancel>
            <AlertDialogAction disabled={answering || (!review?.accept && !note.trim())} onClick={(event) => { event.preventDefault(); void answer(); }}>{answering ? "Enviando…" : review?.accept ? "Aceptar y publicar" : "Rechazar y avisar"}</AlertDialogAction>
          </AlertDialogFooter>
        </AlertDialogContent>
      </AlertDialog>

      <AlertDialog open={deleting !== null} onOpenChange={(next) => { if (!next) setDeleting(null); }}>
        <AlertDialogContent>
          <AlertDialogHeader><AlertDialogTitle>¿Eliminar «{deleting?.name}»?</AlertDialogTitle><AlertDialogDescription>Desaparece de Comunidad. Quien ya la aplicó a su plan la conserva.</AlertDialogDescription></AlertDialogHeader>
          <AlertDialogFooter>
            <AlertDialogCancel>Cancelar</AlertDialogCancel>
            <AlertDialogAction onClick={async () => {
              if (!deleting) return;
              const { error } = await db.from("routine_templates").delete().eq("id", deleting.id);
              if (error) toast.error("No se pudo eliminar."); else toast.success("Rutina eliminada");
              await load();
            }}>Eliminar</AlertDialogAction>
          </AlertDialogFooter>
        </AlertDialogContent>
      </AlertDialog>
    </div>
  );
};

export default AdminRoutines;
