import { useState } from "react";
import { ArrowDown, ArrowUp, Check, ChevronDown, Link2, MoreHorizontal, Plus, Trash2, TrendingDown, Unlink2, X } from "lucide-react";
import { ExerciseThumb } from "@/app/components/ExerciseMedia";
import { Button } from "@/shared/components/ui/button";
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuSeparator, DropdownMenuTrigger } from "@/shared/components/ui/dropdown-menu";
import { hapticSelection, hapticTap } from "@/shared/lib/native";
import {
  addRoutineSet, addRoutineSetDrop, formatRest, parseReps, removeRoutineSet, removeRoutineSetDrop, repsUnit, restLabel, restSeconds, restValue,
  routineSetDrops, routineSetKind, setTarget, typedWeight, updateRoutineSetDrop, weightText, withRoutineSetKind, withSetTarget, type RoutineSetKind,
} from "@/shared/lib/planEditorValues";
import { cn } from "@/shared/lib/utils";
import type { GymExerciseEntry } from "@/shared/types/training";

/** Descansos a elegir, en segundos. Igual que `PlanExerciseRow.rests` en la app. */
export const RESTS = [30, 45, 60, 90, 120, 150, 180, 240, 300];

/** Letra, nombre y color de cada tipo de serie (los mismos que en el entreno). */
export const SET_KIND_EDITOR: Record<RoutineSetKind, { letter: string; title: string; tone: string }> = {
  normal: { letter: "1", title: "Normal", tone: "text-muted-foreground" },
  warmup: { letter: "C", title: "Calentamiento", tone: "bg-primary/15 text-primary" },
  failure: { letter: "F", title: "Al fallo", tone: "bg-[hsl(var(--brand)/0.15)] text-[hsl(var(--brand))]" },
  drop: { letter: "D", title: "Drop set", tone: "bg-[hsl(var(--drop)/0.15)] text-[hsl(var(--drop))]" },
};

const GRID = "grid grid-cols-[32px_minmax(0,1fr)_minmax(0,1fr)_44px] items-center gap-2";

/** Una cifra de la tabla: se toca y se escribe encima, como en el entreno. Salir sin escribir la deja como estaba. */
const Cell = ({ label, value, placeholder, decimal = false, onChange }: { label: string; value: string; placeholder: string; decimal?: boolean; onChange: (text: string) => void }) => {
  const [draft, setDraft] = useState<string | null>(null);
  return (
    <input
      aria-label={label}
      type="text"
      inputMode={decimal ? "decimal" : "numeric"}
      enterKeyHint="done"
      autoComplete="off"
      value={draft ?? value}
      placeholder={placeholder}
      onFocus={(e) => e.currentTarget.select()}
      onChange={(e) => {
        const text = decimal ? e.target.value : e.target.value.replace(/[^\d-]/g, "").slice(0, 7);
        setDraft(text);
        if (decimal || /\d/.test(text)) onChange(text);
      }}
      onBlur={() => setDraft(null)}
      onKeyDown={(e) => { if (e.key === "Enter") e.currentTarget.blur(); }}
      className="scroll-mb-48 h-11 w-full min-w-0 rounded-[10px] border-0 bg-transparent px-1 text-center text-[17px] font-semibold tabular-nums outline-none transition-colors duration-150 placeholder:font-normal placeholder:text-muted-foreground/60 focus:bg-accent"
    />
  );
};

interface Props {
  ex: GymExerciseEntry;
  index: number;
  total: number;
  onChange: (ex: GymExerciseEntry) => void;
  onMove: (dir: -1 | 1) => void;
  onRemove: () => void;
}

/**
 * Un ejercicio de la rutina, igual que en el entreno: su nombre, el descanso y la tabla de series con
 * kg y reps, y «Añadir serie». Lo de vez en cuando (tipo de serie, orden, superserie, quitar) va en su
 * menú. Es `PlanExerciseRow` en la app.
 */
const ExerciseRowEditor = ({ ex, index, total, onChange, onMove, onRemove }: Props) => {
  const series = Math.max(1, Number(ex.series) || 1);
  const seconds = repsUnit(parseReps(ex.reps)) === "s";
  const rest = restSeconds(ex.rest);
  return (
    <li className="border-b border-border px-3 py-4">
      <div className="flex items-center gap-3">
        <ExerciseThumb image={ex.image_url ?? undefined} video={ex.video_url} name={ex.name} muscleGroup={ex.muscle_group} size="md" />
        <div className="min-w-0 flex-1">
          <p className="line-clamp-2 type-headline">{ex.name}</p>
          <DropdownMenu>
            <DropdownMenuTrigger aria-label={`Descanso de ${ex.name}: ${restLabel(ex.rest)}`}
              className="-my-1 flex min-h-9 items-center gap-1 type-footnote tabular-nums text-muted-foreground transition-opacity active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
              Descanso {restLabel(ex.rest)} <ChevronDown className="h-3.5 w-3.5" aria-hidden="true" />
            </DropdownMenuTrigger>
            <DropdownMenuContent align="start">
              {RESTS.map((s) => (
                <DropdownMenuItem key={s} onSelect={() => { void hapticSelection(); if (rest !== s) onChange({ ...ex, rest: restValue(s) }); }}>
                  <span className="flex-1 tabular-nums">{formatRest(s)}</span>
                  {rest === s && <Check className="h-4 w-4" aria-hidden="true" />}
                </DropdownMenuItem>
              ))}
            </DropdownMenuContent>
          </DropdownMenu>
        </div>
        <DropdownMenu>
          <DropdownMenuTrigger aria-label={`Más opciones de ${ex.name}`}
            className="-mr-2 grid h-11 w-11 shrink-0 place-items-center rounded-full text-muted-foreground transition-opacity active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
            <MoreHorizontal className="h-5 w-5" aria-hidden="true" />
          </DropdownMenuTrigger>
          <DropdownMenuContent align="end">
            {index > 0 && <DropdownMenuItem onSelect={() => onMove(-1)}><ArrowUp className="h-4 w-4" aria-hidden="true" /> Subir</DropdownMenuItem>}
            {index < total - 1 && <DropdownMenuItem onSelect={() => onMove(1)}><ArrowDown className="h-4 w-4" aria-hidden="true" /> Bajar</DropdownMenuItem>}
            {index < total - 1 && (
              <DropdownMenuItem onSelect={() => onChange({ ...ex, superset: ex.superset ? null : true })}>
                {ex.superset ? <Unlink2 className="h-4 w-4" aria-hidden="true" /> : <Link2 className="h-4 w-4" aria-hidden="true" />}
                {ex.superset ? "Quitar la superserie" : "Superserie con el siguiente"}
              </DropdownMenuItem>
            )}
            {total > 1 && <DropdownMenuSeparator />}
            <DropdownMenuItem className="text-destructive focus:text-destructive" onSelect={onRemove}><Trash2 className="h-4 w-4" aria-hidden="true" /> Quitar ejercicio</DropdownMenuItem>
          </DropdownMenuContent>
        </DropdownMenu>
      </div>

      <div aria-hidden="true" className={cn(GRID, "mt-3 type-caption1 font-medium text-muted-foreground")}>
        <span className="text-center">Serie</span><span className="text-center">kg</span><span className="text-center">{seconds ? "Seg." : "Reps"}</span><span />
      </div>
      {Array.from({ length: series }, (_, i) => {
        const target = setTarget(ex, i);
        const kind = routineSetKind(ex, i);
        const drops = kind === "drop" ? routineSetDrops(ex, i) ?? [] : [];
        return (
          <div key={i}>
            <div className={GRID}>
              {/* El número, como en el entreno: un toque y eliges el tipo de serie. */}
              <DropdownMenu>
                <DropdownMenuTrigger aria-label={`Serie ${i + 1}: ${SET_KIND_EDITOR[kind].title}. Cambia el tipo`}
                  className="grid h-11 place-items-center focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
                  <span className={cn("grid h-[30px] w-[30px] place-items-center rounded-full text-[15px] font-bold tabular-nums", SET_KIND_EDITOR[kind].tone)}>
                    {kind === "normal" ? i + 1 : SET_KIND_EDITOR[kind].letter}
                  </span>
                </DropdownMenuTrigger>
                <DropdownMenuContent align="start">
                  {(Object.keys(SET_KIND_EDITOR) as RoutineSetKind[]).map((k) => (
                    <DropdownMenuItem key={k} onSelect={() => { void hapticSelection(); if (k !== kind) onChange(withRoutineSetKind(ex, i, k)); }}>
                      <span className="flex-1">{SET_KIND_EDITOR[k].title}</span>
                      {k === kind && <Check className="h-4 w-4" aria-hidden="true" />}
                    </DropdownMenuItem>
                  ))}
                </DropdownMenuContent>
              </DropdownMenu>
              <Cell decimal label={`Peso de la serie ${i + 1} de ${ex.name}`} value={target.weight === "0" ? "" : weightText(target.weight)} placeholder="kg"
                onChange={(text) => onChange(withSetTarget(ex, i, { weight: typedWeight(text) }))} />
              <Cell label={`${seconds ? "Segundos" : "Repeticiones"} de la serie ${i + 1} de ${ex.name}`} value={target.reps.replace(/\s*s$/i, "")} placeholder="10"
                onChange={(text) => onChange(withSetTarget(ex, i, { reps: `${text}${seconds ? "s" : ""}` }))} />
              {series > 1 ? (
                <button type="button" aria-label={`Quitar la serie ${i + 1} de ${ex.name}`} onClick={() => { void hapticTap(); onChange(removeRoutineSet(ex, i)); }}
                  className="grid h-11 w-11 place-items-center text-muted-foreground/70 transition-opacity active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
                  <X className="h-4 w-4" aria-hidden="true" />
                </button>
              ) : <span />}
            </div>
            {drops.map((drop, di) => (
              <div key={di} className={GRID}>
                <TrendingDown className="mx-auto h-4 w-4 text-muted-foreground" aria-hidden="true" />
                <Cell decimal label={`Peso de la bajada ${di + 1} de la serie ${i + 1}`} value={weightText(drop.weight)} placeholder="kg"
                  onChange={(text) => onChange(updateRoutineSetDrop(ex, i, di, { weight: typedWeight(text) }))} />
                <Cell label={`Repeticiones de la bajada ${di + 1} de la serie ${i + 1}`} value={String(drop.reps)} placeholder="10"
                  onChange={(text) => onChange(updateRoutineSetDrop(ex, i, di, { reps: Number.parseInt(text, 10) || 0 }))} />
                <button type="button" aria-label={`Quitar la bajada ${di + 1} de la serie ${i + 1}`} onClick={() => { void hapticTap(); onChange(removeRoutineSetDrop(ex, i, di)); }}
                  className="grid h-11 w-11 place-items-center text-muted-foreground/70 transition-opacity active:opacity-60">
                  <X className="h-4 w-4" aria-hidden="true" />
                </button>
              </div>
            ))}
            {kind === "drop" && (
              <button type="button" onClick={() => { void hapticTap(); onChange(addRoutineSetDrop(ex, i)); }}
                className="ml-10 flex min-h-11 items-center gap-1.5 type-subhead font-semibold text-[hsl(var(--drop))]">
                <Plus className="h-4 w-4" aria-hidden="true" /> Otra bajada
              </button>
            )}
          </div>
        );
      })}
      {series < 10 && (
        <Button type="button" variant="secondary" className="mt-2 w-full" onClick={() => { void hapticTap(); onChange(addRoutineSet(ex)); }}>
          <Plus aria-hidden="true" /> Añadir serie
        </Button>
      )}
      {ex.superset && index < total - 1 && <p className="mt-3 flex items-center gap-1.5 type-footnote text-muted-foreground"><Link2 className="h-3.5 w-3.5" aria-hidden="true" /> Superserie con el siguiente</p>}
    </li>
  );
};

export default ExerciseRowEditor;
