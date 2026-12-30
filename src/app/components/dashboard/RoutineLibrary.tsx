import { useCallback, useEffect, useState } from "react";
import { Bookmark, Plus } from "lucide-react";
import { toast } from "sonner";
import { Button } from "@/shared/components/ui/button";
import { Input } from "@/shared/components/ui/input";
import { Drawer, DrawerContent, DrawerDescription, DrawerFooter, DrawerHeader, DrawerTitle } from "@/shared/components/ui/drawer";
import { supabase } from "@/shared/integrations/supabase/client";
import { hapticNotify, hapticTap } from "@/shared/lib/native";
import {
  applyLibraryRoutine, fetchLibrary, routineFromWeek, saveLibrary, type LibraryRoutine,
} from "@/shared/lib/routineLibrary";
import { fetchCommunityStatus, publishRoutine, unpublishRoutine, type CommunityStatus } from "@/shared/lib/communityPublishing";
import { withoutAnimation } from "@/shared/lib/communityRoutines";
import { useLightMedia } from "@/shared/lib/exerciseLightMedia";
import type { DayPlan } from "@/shared/types/training";

type Client = Parameters<typeof fetchLibrary>[0];
const db = supabase as unknown as Client;
const community = supabase as unknown as Parameters<typeof fetchCommunityStatus>[0];

export type RoutineAsk = { action: "apply" | "delete" | "publish" | "unpublish"; routine: LibraryRoutine };

/**
 * La biblioteca de rutinas propias (sincronizada con el iPhone): lee las guardadas, que Entreno pinta igual
 * que la del plan, ofrece guardar la semana y confirma «Aplicar» y «Borrar».
 */
const RoutineLibrary = ({ userId, plans, refresh = 0, asking, onAsk, onLibrary, onCommunity, onApplied }: {
  userId: string;
  plans: DayPlan[];
  /** Cambia al guardar una rutina en el editor: se vuelve a leer. */
  refresh?: number;
  /** Lo que se pide desde una rutina abierta: aplicarla a la semana o borrarla (se confirma aquí). */
  asking: RoutineAsk | null;
  onAsk: (ask: RoutineAsk | null) => void;
  /** Las guardadas, para pintarlas en Entreno igual que la del plan. */
  onLibrary?: (routines: LibraryRoutine[]) => void;
  /** Tu nombre de autor y cuáles tienes publicadas; null si aún no se puede publicar. */
  onCommunity?: (status: CommunityStatus | null) => void;
  /** El plan nuevo tras aplicar, para pintarlo al instante. */
  onApplied: (plans: DayPlan[]) => void;
}) => {
  const [state, setState] = useState<{ available: boolean; routines: LibraryRoutine[]; activeId: string | null } | null>(null);
  const applying = asking?.action === "apply" ? asking.routine : null;
  const publishing = asking?.action === "publish" ? asking.routine : null;
  const unpublishing = asking?.action === "unpublish" ? asking.routine : null;
  const { map } = useLightMedia();
  const [status, setStatus] = useState<CommunityStatus | null>(null);
  const deleting = asking?.action === "delete" ? asking.routine : null;
  const [naming, setNaming] = useState(false);
  const [name, setName] = useState("");
  const [busy, setBusy] = useState(false);

  const load = useCallback(async () => {
    const next = await fetchLibrary(db, userId);
    setState(next);
    onLibrary?.(next.routines);
    const current = await fetchCommunityStatus(community);
    setStatus(current);
    onCommunity?.(current);
  }, [userId, onLibrary, onCommunity]);
  useEffect(() => { void load(); }, [load, refresh]);

  // Sin las columnas en la base (migración pendiente) la sección no se enseña.
  if (!state?.available) return null;
  const { routines } = state;

  const saveWeek = async () => {
    const routine = routineFromWeek(plans, name, crypto.randomUUID());
    if (!routine) { toast.message("Tu semana no tiene sesiones de gimnasio que guardar."); return; }
    setBusy(true);
    const ok = await saveLibrary(db, userId, [...routines, routine]);
    setBusy(false);
    if (!ok) { void hapticNotify("error"); toast.error("No se pudo guardar. Comprueba la conexión e inténtalo de nuevo."); return; }
    void hapticNotify("success");
    toast.success(`«${routine.name}» guardada`);
    setNaming(false); setName("");
    await load();
  };

  const confirmApply = async () => {
    if (!applying) return;
    setBusy(true);
    const next = await applyLibraryRoutine(db, userId, applying);
    setBusy(false);
    if (!next) { void hapticNotify("error"); toast.error("No se pudo aplicar. Tu plan no ha cambiado."); return; }
    void hapticNotify("success");
    toast.success(`«${applying.name}» en tu semana: ${next.length} ${next.length === 1 ? "sesión" : "sesiones"}`);
    onApplied(next);
    setState((s) => (s ? { ...s, activeId: applying.id } : s));
    onAsk(null);
  };

  const confirmDelete = async () => {
    if (!deleting) return;
    setBusy(true);
    const ok = await saveLibrary(db, userId, routines.filter((r) => r.id !== deleting.id));
    setBusy(false);
    if (!ok) { void hapticNotify("error"); toast.error("No se pudo borrar. Inténtalo de nuevo."); return; }
    void hapticTap();
    onAsk(null);
    await load();
  };

  /** Lo que falta para poder publicarla, o null si está lista. */
  const missing = publishing ? withoutAnimation(publishing.sessions, map) : [];
  const blocked = missing.length ? `Para publicarla, todos sus ejercicios necesitan animación. Falta la de ${missing.join(", ")}.`
    : status && !status.author ? "Pon tu nombre en Ajustes para publicarla: es el autor que se verá." : null;

  const confirmPublish = async () => {
    if (!publishing) return;
    setBusy(true);
    const result = await publishRoutine(community, publishing);
    setBusy(false);
    if ("error" in result) { void hapticNotify("error"); toast.error(result.error); return; }
    void hapticNotify("success");
    toast.success(result.state === "public" ? `«${publishing.name}» ya está en la comunidad` : `«${publishing.name}» enviada: aparecerá cuando la revisemos`);
    onAsk(null);
    await load();
  };

  const confirmUnpublish = async () => {
    if (!unpublishing) return;
    setBusy(true);
    const ok = await unpublishRoutine(community, unpublishing.id);
    setBusy(false);
    if (!ok) { void hapticNotify("error"); toast.error("No se pudo quitar. Inténtalo de nuevo."); return; }
    void hapticTap();
    onAsk(null);
    await load();
  };

  // Con tu semana ya guardada entre las tuyas no hay nada que guardar.
  const weekSaved = plans.some((plan) => routines.some((r) => r.id === plan.routine_id));
  return (
    <>
      {weekSaved ? null : naming ? (
        <form className="surface-card flex gap-2 p-3" onSubmit={(e) => { e.preventDefault(); void saveWeek(); }}>
          <Input autoFocus value={name} onChange={(e) => setName(e.target.value)} placeholder="Nombre de la rutina" aria-label="Nombre de la rutina" />
          <Button type="submit" disabled={busy} className="shrink-0">Guardar</Button>
        </form>
      ) : (
        <button type="button" onClick={() => { void hapticTap(); setNaming(true); }}
          className="surface-card flex min-h-[54px] w-full items-center gap-3 px-4 text-left transition-opacity duration-150 active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
          <Bookmark className="h-[21px] w-[21px] shrink-0" strokeWidth={1.75} aria-hidden="true" />
          <span className="min-w-0 flex-1 type-headline">Guardar mi semana como rutina</span>
          <Plus className="h-5 w-5 shrink-0 text-muted-foreground" strokeWidth={1.75} aria-hidden="true" />
        </button>
      )}

      <Drawer open={applying !== null} onOpenChange={(open) => { if (!open) onAsk(null); }}>
        <DrawerContent className="mx-auto max-w-md">
          <DrawerHeader className="px-5 pt-4 text-left">
            <DrawerTitle>{`¿Poner «${applying?.name ?? ""}» en tu semana?`}</DrawerTitle>
            <DrawerDescription>Tu semana pasa a ser esta rutina: sus sesiones aparecen en Hoy desde ahora. Tu historial y tus récords no cambian.</DrawerDescription>
          </DrawerHeader>
          <DrawerFooter className="gap-2 px-5 pb-5">
            <Button size="lg" className="min-h-11 w-full font-semibold" disabled={busy} onClick={() => void confirmApply()}>
              {busy ? "Un momento…" : "Poner en mi semana"}
            </Button>
            <Button size="lg" variant="ghost" className="min-h-11 w-full font-semibold" onClick={() => onAsk(null)}>Cancelar</Button>
          </DrawerFooter>
        </DrawerContent>
      </Drawer>

      <Drawer open={deleting !== null} onOpenChange={(open) => { if (!open) onAsk(null); }}>
        <DrawerContent className="mx-auto max-w-md">
          <DrawerHeader className="px-5 pt-4 text-left">
            <DrawerTitle>{`¿Borrar «${deleting?.name ?? ""}»?`}</DrawerTitle>
            <DrawerDescription>Se quita de tus rutinas. Tu semana, tu historial y tus récords se quedan como están.</DrawerDescription>
          </DrawerHeader>
          <DrawerFooter className="gap-2 px-5 pb-5">
            <Button size="lg" variant="destructive" className="min-h-11 w-full font-semibold" disabled={busy} onClick={() => void confirmDelete()}>
              {busy ? "Borrando…" : "Borrar rutina"}
            </Button>
            <Button size="lg" variant="ghost" className="min-h-11 w-full font-semibold" onClick={() => onAsk(null)}>Cancelar</Button>
          </DrawerFooter>
        </DrawerContent>
      </Drawer>

      <Drawer open={publishing !== null} onOpenChange={(open) => { if (!open) onAsk(null); }}>
        <DrawerContent className="mx-auto max-w-md">
          <DrawerHeader className="px-5 pt-4 text-left">
            <DrawerTitle>{`¿Publicar «${publishing?.name ?? ""}»?`}</DrawerTitle>
            <DrawerDescription>{blocked ?? `Cualquiera en Autopilot podrá verla y guardarla, con tu nombre: ${status?.author ?? ""}. Tus kilos no se publican.${status?.direct ? "" : " La revisamos antes de que aparezca."}`}</DrawerDescription>
          </DrawerHeader>
          <DrawerFooter className="gap-2 px-5 pb-5">
            {!blocked && <Button size="lg" className="min-h-11 w-full font-semibold" disabled={busy} onClick={() => void confirmPublish()}>{busy ? "Publicando…" : "Publicar"}</Button>}
            <Button size="lg" variant={blocked ? "secondary" : "ghost"} className="min-h-11 w-full font-semibold" onClick={() => onAsk(null)}>{blocked ? "Entendido" : "Cancelar"}</Button>
          </DrawerFooter>
        </DrawerContent>
      </Drawer>

      <Drawer open={unpublishing !== null} onOpenChange={(open) => { if (!open) onAsk(null); }}>
        <DrawerContent className="mx-auto max-w-md">
          <DrawerHeader className="px-5 pt-4 text-left">
            <DrawerTitle>{`¿Quitar «${unpublishing?.name ?? ""}» de la comunidad?`}</DrawerTitle>
            <DrawerDescription>Deja de verse. Sigue en tus rutinas, y quien ya la guardó la conserva.</DrawerDescription>
          </DrawerHeader>
          <DrawerFooter className="gap-2 px-5 pb-5">
            <Button size="lg" variant="destructive" className="min-h-11 w-full font-semibold" disabled={busy} onClick={() => void confirmUnpublish()}>{busy ? "Quitando…" : "Quitar"}</Button>
            <Button size="lg" variant="ghost" className="min-h-11 w-full font-semibold" onClick={() => onAsk(null)}>Cancelar</Button>
          </DrawerFooter>
        </DrawerContent>
      </Drawer>
    </>
  );
};

export default RoutineLibrary;
