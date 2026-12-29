import { useCallback, useEffect, useState } from "react";
import { Bookmark, Plus, Trash2 } from "lucide-react";
import { toast } from "sonner";
import { Button } from "@/shared/components/ui/button";
import { Input } from "@/shared/components/ui/input";
import { Drawer, DrawerContent, DrawerDescription, DrawerFooter, DrawerHeader, DrawerTitle } from "@/shared/components/ui/drawer";
import { supabase } from "@/shared/integrations/supabase/client";
import { hapticNotify, hapticSelection, hapticTap } from "@/shared/lib/native";
import {
  applyLibraryRoutine, fetchLibrary, libraryMeta, routineFromWeek, saveLibrary, type LibraryRoutine,
} from "@/shared/lib/routineLibrary";
import type { DayPlan } from "@/shared/types/training";

type Client = Parameters<typeof fetchLibrary>[0];
const db = supabase as unknown as Client;

/**
 * «Rutinas guardadas»: la biblioteca de rutinas propias (sincronizada con el iPhone) y «Aplicar».
 * Sin menú de tres puntos: cada rutina enseña su acción («Aplicar» o «En tu plan») y la papelera.
 */
const RoutineLibrary = ({ userId, plans, onApplied }: {
  userId: string;
  plans: DayPlan[];
  /** El plan nuevo tras aplicar, para pintarlo al instante. */
  onApplied: (plans: DayPlan[]) => void;
}) => {
  const [state, setState] = useState<{ available: boolean; routines: LibraryRoutine[]; activeId: string | null } | null>(null);
  const [applying, setApplying] = useState<LibraryRoutine | null>(null);
  const [deleting, setDeleting] = useState<LibraryRoutine | null>(null);
  const [naming, setNaming] = useState(false);
  const [name, setName] = useState("");
  const [busy, setBusy] = useState(false);

  const load = useCallback(async () => setState(await fetchLibrary(db, userId)), [userId]);
  useEffect(() => { void load(); }, [load]);

  // Sin las columnas en la base (migración pendiente) la sección no se enseña.
  if (!state?.available) return null;
  const { routines, activeId } = state;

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
    toast.success(`«${applying.name}» aplicada: ${next.length} ${next.length === 1 ? "sesión" : "sesiones"}`);
    onApplied(next);
    setState((s) => (s ? { ...s, activeId: applying.id } : s));
    setApplying(null);
  };

  const confirmDelete = async () => {
    if (!deleting) return;
    setBusy(true);
    const ok = await saveLibrary(db, userId, routines.filter((r) => r.id !== deleting.id));
    setBusy(false);
    if (!ok) { void hapticNotify("error"); toast.error("No se pudo borrar. Inténtalo de nuevo."); return; }
    void hapticTap();
    setDeleting(null);
    await load();
  };

  // Sin rutinas guardadas, una sola fila: nada que explicar.
  if (routines.length === 0 && !naming) return (
    <button type="button" onClick={() => { void hapticTap(); setNaming(true); }}
      className="surface-card flex min-h-[54px] w-full items-center gap-3 px-4 text-left transition-opacity duration-150 active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
      <Bookmark className="h-[21px] w-[21px] shrink-0" strokeWidth={1.75} aria-hidden="true" />
      <span className="min-w-0 flex-1 type-headline">Guardar mi semana como rutina</span>
      <Plus className="h-5 w-5 shrink-0 text-muted-foreground" strokeWidth={1.75} aria-hidden="true" />
    </button>
  );

  return (
    <section aria-labelledby="rutinas-guardadas" className="surface-card space-y-4 p-4">
      {/* La misma tarjeta que las de Hoy y Progreso: icono suelto, título y su contenido. */}
      <div className="flex items-center gap-3">
        <span aria-hidden="true" className="flex h-[26px] w-[26px] shrink-0 items-center justify-center"><Bookmark className="h-[21px] w-[21px]" strokeWidth={1.75} /></span>
        <h3 id="rutinas-guardadas" className="type-headline">Rutinas guardadas</h3>
      </div>

      {routines.length > 0 && (
        <ul className="divide-y divide-border">
          {routines.map((r) => {
            const active = r.id === activeId;
            return (
              <li key={r.id} className="flex min-h-[64px] items-center gap-3 py-3">
                <div className="min-w-0 flex-1">
                  <p className="truncate type-headline leading-none">{r.name}</p>
                  <p className="mt-1 truncate type-footnote text-muted-foreground">{libraryMeta(r)}</p>
                </div>
                {active ? (
                  <span className="type-kicker text-primary">En tu plan</span>
                ) : (
                  <Button type="button" variant="plain" size="sm" className="h-11 px-2 font-semibold text-primary"
                    onClick={() => { void hapticSelection(); setApplying(r); }}>
                    Aplicar
                  </Button>
                )}
                <button type="button" aria-label={`Borrar ${r.name}`} onClick={() => { void hapticSelection(); setDeleting(r); }}
                  className="flex h-11 w-11 shrink-0 items-center justify-center text-muted-foreground transition-opacity active:opacity-60">
                  <Trash2 className="h-[18px] w-[18px]" aria-hidden="true" />
                </button>
              </li>
            );
          })}
        </ul>
      )}

      {naming ? (
        <form className="flex gap-2" onSubmit={(e) => { e.preventDefault(); void saveWeek(); }}>
          <Input autoFocus value={name} onChange={(e) => setName(e.target.value)} placeholder="Nombre de la rutina" aria-label="Nombre de la rutina" />
          <Button type="submit" disabled={busy} className="shrink-0">Guardar</Button>
        </form>
      ) : (
        <Button type="button" variant="secondary" className="w-full font-semibold" onClick={() => { void hapticTap(); setNaming(true); }}>
          Guardar mi semana como rutina
        </Button>
      )}

      <Drawer open={applying !== null} onOpenChange={(open) => { if (!open) setApplying(null); }}>
        <DrawerContent className="mx-auto max-w-md">
          <DrawerHeader className="px-5 pt-4 text-left">
            <DrawerTitle>{`¿Aplicar «${applying?.name ?? ""}»?`}</DrawerTitle>
            <DrawerDescription>Tu semana pasa a ser esta rutina: sus sesiones aparecen en Hoy desde ahora. Tu historial y tus récords no cambian.</DrawerDescription>
          </DrawerHeader>
          <DrawerFooter className="gap-2 px-5 pb-5">
            <Button size="lg" className="min-h-11 w-full font-semibold" disabled={busy} onClick={() => void confirmApply()}>
              {busy ? "Aplicando…" : "Aplicar rutina"}
            </Button>
            <Button size="lg" variant="ghost" className="min-h-11 w-full font-semibold" onClick={() => setApplying(null)}>Cancelar</Button>
          </DrawerFooter>
        </DrawerContent>
      </Drawer>

      <Drawer open={deleting !== null} onOpenChange={(open) => { if (!open) setDeleting(null); }}>
        <DrawerContent className="mx-auto max-w-md">
          <DrawerHeader className="px-5 pt-4 text-left">
            <DrawerTitle>{`¿Borrar «${deleting?.name ?? ""}»?`}</DrawerTitle>
            <DrawerDescription>Se quita de tus rutinas guardadas. Tu plan actual no cambia.</DrawerDescription>
          </DrawerHeader>
          <DrawerFooter className="gap-2 px-5 pb-5">
            <Button size="lg" variant="destructive" className="min-h-11 w-full font-semibold" disabled={busy} onClick={() => void confirmDelete()}>
              {busy ? "Borrando…" : "Borrar rutina"}
            </Button>
            <Button size="lg" variant="ghost" className="min-h-11 w-full font-semibold" onClick={() => setDeleting(null)}>Cancelar</Button>
          </DrawerFooter>
        </DrawerContent>
      </Drawer>
    </section>
  );
};

export default RoutineLibrary;
