import { Check, Plus } from "lucide-react";
import { ExerciseThumb } from "@/app/components/ExerciseMedia";
import { useExerciseImage } from "@/shared/lib/exerciseLightMedia";
import { cn } from "@/shared/lib/utils";

const EXERCISES = [["Press banca", "Pecho"], ["Remo en máquina", "Espalda"], ["Prensa", "Piernas"]] as const;

/** El entreno de práctica del recorrido (`TourScene.workout` en la app): la pantalla del entreno con datos de ejemplo. Nada se guarda. */
export default function TourWorkout({ did }: { did: readonly string[] }) {
  const figure = useExerciseImage(EXERCISES[0][0], null, true);
  const sets = did.includes("addSet") ? 4 : 3;
  const rest = did.includes("check0");
  return (
    <div data-testid="tour-workout" className="absolute inset-0 overflow-y-auto bg-background px-4 pb-48 pt-[calc(var(--safe-top)+12px)] animate-in fade-in duration-300">
      <div className="mx-auto max-w-[480px]">
        <div className="flex items-center justify-between"><span className="type-headline tabular-nums">06:12</span><span className="rounded-[14px] bg-secondary px-4 py-2 type-headline text-muted-foreground">Finalizar</span></div>
        <div className="mt-4 flex gap-3">{EXERCISES.map(([name, muscle], i) => <span key={name} className={cn("rounded-[14px] p-0.5", i === 0 && "ring-2 ring-foreground")}><ExerciseThumb name={name} image={null} muscleGroup={muscle} /></span>)}</div>
        <div className="tone-beige mt-3 grid h-[150px] place-items-center overflow-hidden rounded-card">{figure && <img src={figure} alt="" className="cover-figure h-[140px] object-contain" />}</div>
        <h2 className="mt-4 type-title2">Press banca</h2>
        <p className="type-footnote text-muted-foreground">3 series · 10 reps · 90 s</p>
        <div className="mt-3 grid grid-cols-[44px_1fr_1fr_48px] items-center text-center type-footnote text-muted-foreground"><span>Serie</span><span>kg</span><span>Reps</span><span /></div>
        {Array.from({ length: sets }, (_, i) => {
          const done = i === 0 && rest;
          return (
            <div key={i} className={cn("mt-1 grid h-[52px] grid-cols-[44px_1fr_1fr_48px] items-center rounded-[14px] text-center transition-colors duration-300", done && "bg-[hsl(var(--done-row))]", i === 3 && "animate-in fade-in slide-in-from-top-2 duration-300")}>
              <span className="type-subhead font-semibold">{i + 1}</span>
              <span data-tour={`kg${i}`} className="type-headline tabular-nums">{did.includes("kg0") && i === 0 ? "62,5" : "60"}</span>
              <span className="type-headline tabular-nums">10</span>
              <span data-tour={`check${i}`} className={cn("mx-auto grid h-8 w-8 place-items-center rounded-[10px]", done ? "bg-[hsl(var(--brand))] text-black" : "bg-secondary text-muted-foreground")}><Check className="h-4 w-4" strokeWidth={3} /></span>
            </div>
          );
        })}
        <div data-tour="addSet" className="mt-3 flex h-12 items-center justify-center gap-2 rounded-[14px] bg-secondary type-headline"><Plus className="h-4 w-4" />Añadir serie</div>
        {rest && <div data-tour="rest" className="mt-3 flex items-center justify-between rounded-card bg-secondary px-4 py-3 animate-in fade-in duration-300"><span><span className="block type-footnote text-muted-foreground">Descanso</span><span className="type-title2 tabular-nums">{did.includes("rest") ? "01:42" : "01:29"}</span></span><span className="type-headline">Saltar</span></div>}
      </div>
    </div>
  );
}
