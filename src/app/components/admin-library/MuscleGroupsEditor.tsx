import { useMemo, useState } from "react";
import { ChevronDown, ChevronUp, Pencil, Plus, Trash2, Check, X } from "lucide-react";
import { Button } from "@/shared/components/ui/button";
import { Input } from "@/shared/components/ui/input";
import { Spinner } from "@/shared/components/ui/spinner";
import {
  AlertDialog, AlertDialogAction, AlertDialogCancel, AlertDialogContent, AlertDialogDescription,
  AlertDialogFooter, AlertDialogHeader, AlertDialogTitle,
} from "@/shared/components/ui/alert-dialog";
import { toast } from "sonner";
import { hapticTap } from "@/shared/lib/native";
import { errorMessage } from "@/shared/lib/runtimeValues";
import {
  createMuscleGroup, deleteMuscleGroup, moveMuscleGroup, renameMuscleGroup, useMuscleGroups,
  type MuscleGroup,
} from "@/shared/lib/muscleGroups";

/**
 * Admin → Ejercicios: catálogo editable de grupos musculares (`muscle_groups`).
 * Añadir, renombrar, reordenar y eliminar. Renombrar o eliminar un grupo actualiza
 * también los ejercicios que lo usaban, así la biblioteca no se queda con huérfanos.
 */
export const MuscleGroupsEditor = ({ onChanged }: { onChanged?: () => void } = {}) => {
  const { groups } = useMuscleGroups();
  const [name, setName] = useState("");
  const [busy, setBusy] = useState(false);
  const [editing, setEditing] = useState<{ id: string; value: string } | null>(null);
  const [deleting, setDeleting] = useState<MuscleGroup | null>(null);

  const fallback = useMemo(() => groups.length > 0 && groups.every((group) => group.id.startsWith("fallback-")), [groups]);

  const run = async (action: () => Promise<unknown>, ok: string, refresh = false) => {
    setBusy(true);
    try {
      await action();
      toast.success(ok);
      // Renombrar o eliminar toca los ejercicios: la lista se vuelve a pedir para verlo al momento.
      if (refresh) onChanged?.();
    } catch (e) {
      toast.error(errorMessage(e));
    } finally {
      setBusy(false);
    }
  };

  const add = () => {
    const clean = name.trim();
    if (!clean) return;
    void hapticTap();
    void run(async () => {
      await createMuscleGroup(clean);
      setName("");
    }, `«${clean}» añadido`);
  };

  return (
    <section aria-labelledby="muscle-groups-title" className="space-y-3 rounded-[22px] bg-card p-5">
      <div className="flex items-start justify-between gap-3">
        <div className="min-w-0">
          <h2 id="muscle-groups-title" className="type-headline">Grupos musculares</h2>
          <p className="mt-1 type-footnote text-muted-foreground">
            Los del formulario y el filtro de ejercicios. Renombrar o eliminar un grupo lo cambia también en sus ejercicios.
          </p>
        </div>
        <span className="shrink-0 rounded-full bg-secondary px-2.5 py-1 type-caption1 font-semibold text-muted-foreground">
          {groups.length}
        </span>
      </div>

      <div className="flex items-center gap-2">
        <Input
          value={name}
          onChange={(event) => setName(event.target.value)}
          onKeyDown={(event) => { if (event.key === "Enter") add(); }}
          placeholder="Nuevo grupo (p. ej. Abdominales)"
          aria-label="Nombre del nuevo grupo muscular"
          autoCapitalize="sentences"
          enterKeyHint="done"
        />
        <Button type="button" size="sm" disabled={busy || !name.trim()} onClick={add} className="shrink-0">
          <Plus className="h-4 w-4" aria-hidden="true" />
          Añadir
        </Button>
      </div>

      {fallback && (
        <p role="status" className="type-footnote text-destructive">
          Falta aplicar la migración de grupos musculares: ejecuta supabase db push para poder guardar cambios.
        </p>
      )}

      <ul className="space-y-1.5" aria-label="Grupos musculares">
        {groups.map((group, index) => {
          const editingThis = editing?.id === group.id;
          return (
            <li key={group.id} className="flex min-h-12 items-center gap-1 rounded-[14px] bg-secondary px-2 py-1.5">
              {editingThis ? (
                <>
                  <Input
                    value={editing.value}
                    onChange={(event) => setEditing({ id: group.id, value: event.target.value })}
                    onKeyDown={(event) => {
                      if (event.key === "Enter" && editing.value.trim()) {
                        void run(async () => {
                          await renameMuscleGroup(group.id, group.name, editing.value);
                          setEditing(null);
                        }, "Grupo renombrado", true);
                      }
                      if (event.key === "Escape") setEditing(null);
                    }}
                    aria-label={`Nuevo nombre para ${group.name}`}
                    autoFocus
                    className="min-w-0 flex-1"
                  />
                  <button
                    type="button"
                    aria-label="Guardar nombre"
                    disabled={busy || !editing.value.trim()}
                    onClick={() => { void hapticTap(); void run(async () => { await renameMuscleGroup(group.id, group.name, editing.value); setEditing(null); }, "Grupo renombrado", true); }}
                    className="flex h-11 w-11 shrink-0 items-center justify-center rounded-full text-primary active:opacity-60 disabled:opacity-40"
                  >
                    <Check className="h-[18px] w-[18px]" strokeWidth={2.5} aria-hidden="true" />
                  </button>
                  <button
                    type="button"
                    aria-label="Cancelar"
                    onClick={() => setEditing(null)}
                    className="flex h-11 w-11 shrink-0 items-center justify-center rounded-full text-muted-foreground active:opacity-60"
                  >
                    <X className="h-[18px] w-[18px]" strokeWidth={2} aria-hidden="true" />
                  </button>
                </>
              ) : (
                <>
                  <span className="min-w-0 flex-1 truncate type-body">{group.name}</span>
                  <button
                    type="button"
                    aria-label={`Subir ${group.name}`}
                    disabled={busy || index === 0}
                    onClick={() => { void hapticTap(); void run(() => moveMuscleGroup(group.id, -1), "Orden guardado"); }}
                    className="flex h-10 w-9 shrink-0 items-center justify-center rounded-full text-muted-foreground active:opacity-60 disabled:opacity-25"
                  >
                    <ChevronUp className="h-[18px] w-[18px]" strokeWidth={2} aria-hidden="true" />
                  </button>
                  <button
                    type="button"
                    aria-label={`Bajar ${group.name}`}
                    disabled={busy || index === groups.length - 1}
                    onClick={() => { void hapticTap(); void run(() => moveMuscleGroup(group.id, 1), "Orden guardado"); }}
                    className="flex h-10 w-9 shrink-0 items-center justify-center rounded-full text-muted-foreground active:opacity-60 disabled:opacity-25"
                  >
                    <ChevronDown className="h-[18px] w-[18px]" strokeWidth={2} aria-hidden="true" />
                  </button>
                  <button
                    type="button"
                    aria-label={`Renombrar ${group.name}`}
                    disabled={busy}
                    onClick={() => { void hapticTap(); setEditing({ id: group.id, value: group.name }); }}
                    className="flex h-10 w-9 shrink-0 items-center justify-center rounded-full text-muted-foreground active:opacity-60"
                  >
                    <Pencil className="h-[16px] w-[16px]" strokeWidth={2} aria-hidden="true" />
                  </button>
                  <button
                    type="button"
                    aria-label={`Eliminar ${group.name}`}
                    disabled={busy}
                    onClick={() => { void hapticTap(); setDeleting(group); }}
                    className="flex h-10 w-9 shrink-0 items-center justify-center rounded-full text-muted-foreground active:opacity-60 hover:text-destructive"
                  >
                    <Trash2 className="h-[16px] w-[16px]" strokeWidth={2} aria-hidden="true" />
                  </button>
                </>
              )}
            </li>
          );
        })}
      </ul>

      {busy && <div className="flex justify-center py-1"><Spinner size="sm" /></div>}

      <AlertDialog open={deleting !== null} onOpenChange={(open) => !open && setDeleting(null)}>
        <AlertDialogContent>
          <AlertDialogHeader>
            <AlertDialogTitle>¿Eliminar «{deleting?.name}»?</AlertDialogTitle>
            <AlertDialogDescription>
              Dejará de aparecer en el formulario y el filtro. Los ejercicios que lo usaban quedan sin grupo; no se borra ningún ejercicio.
            </AlertDialogDescription>
          </AlertDialogHeader>
          <AlertDialogFooter>
            <AlertDialogCancel>Cancelar</AlertDialogCancel>
            <AlertDialogAction
              onClick={() => {
                const group = deleting;
                setDeleting(null);
                if (group) void run(() => deleteMuscleGroup(group.id, group.name), `«${group.name}» eliminado`, true);
              }}
            >
              Eliminar
            </AlertDialogAction>
          </AlertDialogFooter>
        </AlertDialogContent>
      </AlertDialog>
    </section>
  );
};

export default MuscleGroupsEditor;
