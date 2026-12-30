import { useState } from "react";
import { ArrowDown, ArrowUp, Check, ChevronDown, Link2, MoreHorizontal, Plus, Trash2, TrendingDown, Unlink2, X } from "lucide-react";
import { ExerciseThumb } from "@/app/components/ExerciseMedia";
import { sessionFigure } from "@/app/components/session/SessionCover";
import SetTypeSheet, { SET_KIND_TONE } from "@/app/components/dashboard/SetTypeSheet";
import { Button } from "@/shared/components/ui/button";
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuSeparator, DropdownMenuTrigger } from "@/shared/components/ui/dropdown-menu";
import { hapticSelection, hapticTap } from "@/shared/lib/native";
import {
  addRoutineSet, addRoutineSetDrop, formatRest, parseReps, removeRoutineSet, removeRoutineSetDrop, repsUnit, REST_LIMITS, restBase, restLabel, restSeconds, restValue,
  routineSetDrops, routineSetKind, setTarget, typedWeight, updateRoutineSetDrop, weightText, withRoutineSetKind, withSetTarget,
} from "@/shared/lib/planEditorValues";
import { SET_KINDS } from "@/shared/lib/workoutSet";
import { cn } from "@/shared/lib/utils";
import type { GymExerciseEntry } from "@/shared/types/training";

/** Descansos a elegir, en segundos. Igual que `PlanExerciseRow.rests` en la app. */
export const RESTS = [30, 45, 60, 90, 120, 150, 180, 240, 300];

const GRID = "grid grid-cols-[32px_minmax(0,1fr)_minmax(0,1fr)_44px] items-center gap-2";

/** Descanso como el reloj del entreno: «01:30». */
const clock = (s: number) => `${String(Math.floor(s / 60)).padStart(2, "0")}:${String(s % 60).padStart(2, "0")}`;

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
  /** El siguiente ejercicio, para la superserie. */
  next?: string;
  onChange: (ex: GymExerciseEntry) => void;
  onMove: (dir: -1 | 1) => void;
  onRemove: () => void;
}

/**
 * Un ejercicio de la rutina, igual que en el entreno activo: su figura, el nombre, las series en su bloque
 * oliva con kg y reps, «Añadir serie» y la tarjeta de descanso. Lo de vez en cuando (tipo de serie, orden, superserie, quitar) va en su
 * menú. Es `PlanExerciseRow` en la app.
 */
const ExerciseRowEditor = ({ ex, index, total, next, onChange, onMove, onRemove }: Props) => {
  /** La serie cuyo tipo se elige en la hoja «Tipo de serie». */
  const [typeOf, setTypeOf] = useState<number | null>(null);
  const series = Math.max(1, Number(ex.series) || 1);
  const seconds = repsUnit(parseReps(ex.reps)) === "s";
  const rest = restSeconds(ex.rest);
  const figure = sessionFigure([ex.name]);
  const adjustRest = (delta: number) => {
    void hapticTap();
    onChange({ ...ex, rest: restValue(Math.min(REST_LIMITS.max, Math.max(REST_LIMITS.min, restBase(ex.rest) + delta))) });
  };
  return (
    <div>
      <div className={cn("flex h-[168px] items-center justify-center overflow-hidden rounded-[20px]", figure ? "tone-beige cover-light p-3" : "bg-card")}>
        {figure
          ? <img src={figure} alt="" decoding="async" className="cover-figure h-full w-full object-contain" />
          : <ExerciseThumb image={ex.image_url ?? undefined} video={ex.video_url} name={ex.name} muscleGroup={ex.muscle_group} size="xl" className="!h-[144px] !w-[144px]" />}
      </div>
      <div className="mt-4 flex items-center gap-3">
        <p className="line-clamp-2 min-w-0 flex-1 type-title2">{ex.name}</p>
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

      <div aria-hidden="true" className={cn(GRID, "mt-2 px-1.5 pb-1.5 type-caption1 font-medium text-muted-foreground")}>
        <span className="text-center">Serie</span><span className="text-center">kg</span><span className="text-center">{seconds ? "Seg." : "Reps"}</span><span />
      </div>
      {/* Las series, en el mismo bloque oliva que las hechas del entreno. */}
      <div className="rounded-[14px] bg-[hsl(var(--done-row))] px-1.5 py-1">
      {Array.from({ length: series }, (_, i) => {
        const target = setTarget(ex, i);
        const kind = routineSetKind(ex, i);
        const drops = kind === "drop" ? routineSetDrops(ex, i) ?? [] : [];
        return (
          <div key={i}>
            <div className={cn(GRID, "py-1.5")}>
              {/* El número, como en el entreno: un toque y eliges el tipo de serie. */}
              <button type="button" aria-label={`Serie ${i + 1}: ${SET_KINDS.find((k) => k.kind === kind)?.title}. Cambia el tipo`}
                onClick={() => { void hapticSelection(); setTypeOf(i); }}
                className="grid h-11 place-items-center focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
                <span className={cn("grid h-[30px] w-[30px] place-items-center rounded-full text-[15px] font-bold tabular-nums", SET_KIND_TONE[kind] || "text-[hsl(var(--brand))]")}>
                  {kind === "normal" ? i + 1 : SET_KINDS.find((k) => k.kind === kind)?.letter}
                </span>
              </button>
              <Cell decimal label={`Peso de la serie ${i + 1} de ${ex.name}`} value={target.weight === "0" ? "" : weightText(target.weight)} placeholder="kg"
                onChange={(text) => onChange(withSetTarget(ex, i, { weight: typedWeight(text) }))} />
              <Cell label={`${seconds ? "Segundos" : "Repeticiones"} de la serie ${i + 1} de ${ex.name}`} value={target.reps.replace(/\s*s$/i, "")} placeholder="10"
                onChange={(text) => onChange(withSetTarget(ex, i, { reps: `${text}${seconds ? "s" : ""}` }))} />
              {series > 1 ? (
                <button type="button" aria-label={`Quitar la serie ${i + 1} de ${ex.name}`} onClick={() => { void hapticTap(); onChange(removeRoutineSet(ex, i)); }}
                  className="grid h-11 w-11 place-items-center text-muted-foreground transition-opacity active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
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
                  className="grid h-11 w-11 place-items-center text-muted-foreground transition-opacity active:opacity-60">
                  <X className="h-4 w-4" aria-hidden="true" />
                </button>
              </div>
            ))}
            {kind === "drop" && (
              <button type="button" onClick={() => { void hapticTap(); onChange(addRoutineSetDrop(ex, i)); }}
                className="ml-10 flex min-h-11 items-center gap-1.5 type-subhead font-semibold text-foreground">
                <Plus className="h-4 w-4" aria-hidden="true" /> Otra bajada
              </button>
            )}
          </div>
        );
      })}
      </div>
      {series < 10 && (
        <Button type="button" variant="secondary" className="mt-2 w-full" onClick={() => { void hapticTap(); onChange(addRoutineSet(ex)); }}>
          <Plus aria-hidden="true" /> Añadir serie
        </Button>
      )}
      {/* El descanso, con la misma tarjeta que en el entreno: más llena cuanto más largo. */}
      <div className="relative mt-3 flex items-center gap-1 overflow-hidden rounded-card bg-card py-2.5 pl-[18px] pr-2">
        <span aria-hidden="true" className="absolute inset-y-0 left-0 bg-[hsl(var(--done-row))] transition-[width] duration-300 motion-reduce:transition-none" style={{ width: `${Math.min(100, (restBase(ex.rest) / 300) * 100)}%` }} />
        <DropdownMenu>
          <DropdownMenuTrigger aria-label={`Descanso de ${ex.name}: ${restLabel(ex.rest)}`}
            className="relative min-w-0 flex-1 text-left transition-opacity active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
            <span className="flex items-center gap-1 type-footnote text-muted-foreground">Descanso <ChevronDown className="h-3.5 w-3.5" aria-hidden="true" /></span>
            <span className="block truncate type-title1 tabular-nums">{rest === null && String(ex.rest ?? "").trim() ? restLabel(ex.rest) : clock(restBase(ex.rest))}</span>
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
        <Button type="button" variant="plain" aria-label={`Quitar 15 segundos al descanso de ${ex.name}`} onClick={() => adjustRest(-15)} className="relative h-11 px-2.5 type-headline tabular-nums text-foreground">−15 s</Button>
        <Button type="button" variant="plain" aria-label={`Añadir 15 segundos al descanso de ${ex.name}`} onClick={() => adjustRest(15)} className="relative h-11 px-2.5 type-headline tabular-nums text-foreground">+15 s</Button>
      </div>
      {ex.superset && index < total - 1 && <p className="mt-3 flex items-center gap-1.5 type-footnote text-muted-foreground"><Link2 className="h-3.5 w-3.5" aria-hidden="true" /> Superserie con el siguiente</p>}
      <SetTypeSheet open={typeOf !== null} onOpenChange={(open) => { if (!open) setTypeOf(null); }}
        current={typeOf === null ? null : routineSetKind(ex, typeOf)} linked={Boolean(ex.superset) && index < total - 1} next={next} canRemove={series > 1}
        onPick={(kind) => {
          if (typeOf === null) return;
          void (kind ? hapticSelection() : hapticTap());
          if (!kind) onChange(removeRoutineSet(ex, typeOf));
          else if (kind !== routineSetKind(ex, typeOf)) onChange(withRoutineSetKind(ex, typeOf, kind));
          setTypeOf(null);
        }}
        onSuperset={() => { void hapticSelection(); onChange({ ...ex, superset: ex.superset ? null : true }); setTypeOf(null); }} />
    </div>
  );
};

export default ExerciseRowEditor;
