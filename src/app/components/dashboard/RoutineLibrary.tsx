import { useCallback, useEffect, useRef, useState } from "react";
import { toast } from "sonner";
import { Button } from "@/shared/components/ui/button";
import { Drawer, DrawerContent, DrawerDescription, DrawerFooter, DrawerHeader, DrawerTitle } from "@/shared/components/ui/drawer";
import { supabase } from "@/shared/integrations/supabase/client";
import { hapticNotify, hapticTap } from "@/shared/lib/native";
import {
  applyLibraryRoutine, fetchLibrary, routinePlan, saveLibrary, type LibraryRoutine,
} from "@/shared/lib/routineLibrary";
import { fetchCommunityStatus, publishRoutine, unpublishRoutine, type CommunityStatus } from "@/shared/lib/communityPublishing";
import { fetchRoutineFriends, fetchSharedRoutines, leaveShared, type RoutineFriend, type SharedRoutine } from "@/shared/lib/routineShares";
import ShareRoutineSheet from "@/app/components/dashboard/ShareRoutineSheet";
import { publishProblems } from "@/shared/lib/publishRules";
import { useRoutineLimits } from "@/shared/lib/routineRules";
import { withoutAnimation } from "@/shared/lib/communityRoutines";
import { useLightMedia } from "@/shared/lib/exerciseLightMedia";
import type { DayPlan } from "@/shared/types/training";

type Client = Parameters<typeof fetchLibrary>[0];
const db = supabase as unknown as Client;
const community = supabase as unknown as Parameters<typeof fetchCommunityStatus>[0];

export type RoutineAsk = { action: "apply" | "delete" | "publish" | "unpublish" | "share"; routine: LibraryRoutine };

/**
 * La biblioteca de rutinas propias (sincronizada con el iPhone): lee las guardadas, que Entreno pinta igual
 * que la del plan, y confirma «Aplicar» y «Borrar».
 */
const RoutineLibrary = ({ userId, refresh = 0, asking, onAsk, onLibrary, onCommunity, onShared, friends = [], onFriends, plans, onApplied }: {
  userId: string;
  /** Cambia al guardar una rutina en el editor: se vuelve a leer. */
  refresh?: number;
  /** Lo que se pide desde una rutina abierta: aplicarla a la semana o borrarla (se confirma aquí). */
  asking: RoutineAsk | null;
  onAsk: (ask: RoutineAsk | null) => void;
  /** Las guardadas, para pintarlas en Entreno igual que la del plan. */
  onLibrary?: (routines: LibraryRoutine[], available: boolean) => void;
  /** Tu nombre de autor y cuáles tienes publicadas; null si aún no se puede publicar. */
  onCommunity?: (status: CommunityStatus | null) => void;
  /** Lo que te han pasado tus amigos; null si aún no se puede compartir. */
  onShared?: (routines: SharedRoutine[] | null) => void;
  /** Con quién tienes cada rutina. */
  friends?: RoutineFriend[];
  onFriends?: (friends: RoutineFriend[]) => void;
  /** Tu semana ahora: si aplicar falla, vuelve a ser esta. */
  plans: DayPlan[];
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
  const [busy, setBusy] = useState(false);

  const onLibraryRef = useRef(onLibrary);
  onLibraryRef.current = onLibrary;
  const limits = useRoutineLimits();
  const loadFriends = useCallback(async () => { onFriends?.(await fetchRoutineFriends(community)); }, [onFriends]);
  // Cada cosa se pinta en cuanto llega, sin esperar a las demás.
  const load = useCallback(async () => {
    await Promise.all([
      fetchLibrary(db, userId).then((next) => { setState(next); onLibraryRef.current?.(next.routines, next.available); }),
      fetchCommunityStatus(community).then((current) => { setStatus(current); onCommunity?.(current); }),
      fetchSharedRoutines(community).then((shared) => onShared?.(shared)),
      loadFriends(),
    ]);
  }, [userId, onCommunity, onShared, loadFriends]);
  useEffect(() => { void load(); }, [load, refresh]);
  // Al volver a la app, lo que un amigo te acaba de pasar ya está.
  useEffect(() => {
    const back = () => { if (document.visibilityState === "visible") { void fetchSharedRoutines(community).then((shared) => onShared?.(shared)); void loadFriends(); } };
    document.addEventListener("visibilitychange", back);
    return () => document.removeEventListener("visibilitychange", back);
  }, [onShared, loadFriends]);

  // Sin las columnas en la base (migración pendiente) la sección no se enseña.
  const sharing = <ShareRoutineSheet routine={asking?.action === "share" ? asking.routine : null} shared={friends} onSent={() => void loadFriends()} onClose={() => onAsk(null)} />;
  if (!state?.available) return sharing;
  const { routines } = state;

  const confirmApply = async () => {
    if (!applying) return;
    // Tu semana cambia al tocar; se guarda por detrás y, si falla, vuelve a estar como antes.
    const before = plans, next = routinePlan(applying);
    if (next.length === 0) return;
    void hapticNotify("success");
    onApplied(next);
    onAsk(null);
    if (await applyLibraryRoutine(db, userId, applying)) { setState((s) => (s ? { ...s, activeId: applying.id } : s)); return; }
    onApplied(before);
    void hapticNotify("error");
    toast.error("No se pudo guardar. Tu semana sigue como estaba.");
  };

  const confirmDelete = async () => {
    if (!deleting) return;
    const left = routines.filter((r) => r.id !== deleting.id);
    void hapticTap();
    onLibrary?.(left, true);
    onAsk(null);
    if (await saveLibrary(db, userId, left)) {
      setState((s) => (s ? { ...s, routines: left } : s));
      if (friends.some((friend) => friend.routine_key === deleting.id)) { await leaveShared(community, deleting.id); void loadFriends(); }
      return;
    }
    onLibrary?.(routines, true);
    void hapticNotify("error");
    toast.error("No se pudo borrar. Inténtalo de nuevo.");
  };

  /** Lo que falta para poder publicarla, o null si está lista. */
  const missing = publishing ? withoutAnimation(publishing.sessions, map) : [];
  const problems = publishing ? publishProblems(publishing.name, publishing.sessions, limits) : [];
  const blocked = problems.length ? `Antes de publicarla: ${problems.join(" ")}`
    : missing.length ? `Para publicarla, todos sus ejercicios necesitan animación. Falta la de ${missing.join(", ")}.`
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

  return (
    <>
      {sharing}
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
