import { useEffect, useRef, useState } from "react";
import { Plus } from "lucide-react";
import { ExerciseThumb } from "@/app/components/ExerciseMedia";
import { HueTile, sessionFigure } from "@/app/components/session/SessionCover";
import ExerciseRowEditor from "@/app/components/dashboard/ExerciseRowEditor";
import { Button } from "@/shared/components/ui/button";
import { hapticSelection, hapticTap } from "@/shared/lib/native";
import { rowKeys } from "@/shared/lib/planEditorValues";
import { cn } from "@/shared/lib/utils";
import type { GymExerciseEntry } from "@/shared/types/training";

interface Props {
  exercises: GymExerciseEntry[];
  onChange: (fn: (list: GymExerciseEntry[]) => GymExerciseEntry[]) => void;
  onAdd: () => void;
}

/**
 * Los ejercicios de una sesión que se crea o se edita, como en el entreno activo: las miniaturas arriba
 * con «+» al final y, debajo, el ejercicio elegido con sus series y su descanso (`SessionExercises` en la app).
 */
const SessionExercises = ({ exercises, onChange, onAdd }: Props) => {
  const [selected, setSelected] = useState(0);
  const count = useRef(exercises.length);
  const strip = useRef<HTMLDivElement>(null);
  const keys = rowKeys(exercises);
  const current = Math.min(selected, Math.max(0, exercises.length - 1));

  // Al añadir, se abre el primero de los nuevos: es el que toca rellenar.
  useEffect(() => {
    if (exercises.length > count.current && count.current > 0) setSelected(count.current);
    count.current = exercises.length;
  }, [exercises.length]);

  useEffect(() => {
    const row = strip.current, tile = row?.children[current] as HTMLElement | undefined;
    if (row && tile) row.scrollTo?.({ left: tile.offsetLeft - (row.clientWidth - tile.clientWidth) / 2, behavior: "smooth" });
  }, [current, exercises.length]);

  if (exercises.length === 0) {
    return (
      <Button type="button" variant="secondary" className="h-12 w-full rounded-[14px]" onClick={() => { void hapticSelection(); onAdd(); }}>
        <Plus aria-hidden="true" /> Añadir ejercicios
      </Button>
    );
  }

  return (
    <div>
      <div ref={strip} role="group" aria-label="Ejercicios de la sesión" data-no-swipe data-vaul-no-drag className="relative -mx-4 flex gap-2.5 overflow-x-auto px-4 py-1 [scrollbar-width:none] [&::-webkit-scrollbar]:hidden">
        {exercises.map((item, i) => (
          <button key={keys[i]} type="button" aria-pressed={i === current} aria-label={`${i + 1}. ${item.name}`}
            onClick={() => { if (i !== current) { void hapticSelection(); setSelected(i); } }}
            className={cn("shrink-0 rounded-[18px] [touch-action:manipulation]", i === current && "outline outline-[2.5px] outline-offset-[-1px] outline-foreground")}>
            {sessionFigure([item.name])
              ? <HueTile exercises={[item.name]} size={64} />
              : <span className="block rounded-[18px] bg-card p-1.5"><ExerciseThumb image={item.image_url ?? undefined} name={item.name} muscleGroup={item.muscle_group} className="!h-[52px] !w-[52px]" /></span>}
          </button>
        ))}
        <button type="button" aria-label="Añadir ejercicios" onClick={() => { void hapticTap(); onAdd(); }}
          className="flex h-16 w-16 shrink-0 items-center justify-center rounded-[18px] bg-card text-foreground transition-opacity active:opacity-60">
          <Plus className="h-5 w-5" strokeWidth={1.75} aria-hidden="true" />
        </button>
      </div>
      <div className="mt-2">
        {exercises.map((ex, i) => i === current && (
          <ExerciseRowEditor key={keys[i]} ex={ex} index={i} total={exercises.length} next={exercises[i + 1]?.name}
            onChange={(next) => onChange((list) => list.map((item, k) => (k === i ? next : item)))}
            onMove={(dir) => {
              const j = i + dir;
              if (j < 0 || j >= exercises.length) return;
              onChange((list) => { const next = [...list]; [next[i], next[j]] = [next[j], next[i]]; return next; });
              setSelected(j);
            }}
            onRemove={() => { onChange((list) => list.filter((_, k) => k !== i)); setSelected(Math.max(0, i - 1)); }} />
        ))}
      </div>
    </div>
  );
};

export default SessionExercises;
