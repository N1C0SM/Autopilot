import { useMemo, useState } from "react";
import { Plus, X } from "lucide-react";
import { toast } from "sonner";
import { MedalArt } from "@/app/components/habit/ProgressArt";
import type { useChallenges } from "@/app/components/habit/useChallenges";
import { Button } from "@/shared/components/ui/button";
import { challengeMedal, challengeProgress, challengeValue, MAX_CHALLENGES, parseChallenge, suggestChallenges, type Challenge, type ChallengeDraft } from "@/shared/lib/challenges";
import { COMMUNITY_ROUTINES } from "@/shared/lib/communityRoutines";
import { toYmd } from "@/shared/lib/habit";
import { hapticNotify, hapticSelection } from "@/shared/lib/native";
import { cn } from "@/shared/lib/utils";
import type { ExerciseHistoryEntry } from "@/shared/lib/workoutMetrics";

/** La barra de un logro o de un reto. */
export const GoalBar = ({ progress, className }: { progress: number; className?: string }) => (
  <span aria-hidden="true" className={cn("block h-1.5 overflow-hidden rounded-full bg-foreground/10", className)}>
    <span className="block h-full rounded-full bg-[hsl(var(--brand))]" style={{ width: `${Math.round(Math.min(1, Math.max(0, progress)) * 100)}%` }} />
  </span>
);

const KNOWN = COMMUNITY_ROUTINES.flatMap((routine) => routine.days.flatMap((day) => (day.exercises ?? []).map((exercise) => exercise.name)));

/** «Tus retos»: los que tienes en marcha, uno que escribes tú y los que te proponemos (`ChallengesSection` en la app). */
export default function Challenges({ store, history }: { store: ReturnType<typeof useChallenges>; history: Record<string, ExerciseHistoryEntry[]> }) {
  const [input, setInput] = useState("");
  const today = toYmd(new Date());
  const { items, save } = store;
  const open = items.filter((c) => !c.done);
  const ideas = useMemo(() => suggestChallenges(history, items, today), [history, items, today]);
  const full = open.length >= MAX_CHALLENGES;
  const add = (draft: ChallengeDraft) => {
    const next: Challenge = { ...draft, id: crypto.randomUUID(), from: today, done: null };
    if (next.kind !== "manual" && challengeValue(next, history) >= next.target) { toast.error("Eso ya lo has hecho. Ponte uno más alto."); return false; }
    void hapticSelection();
    save([...items, next]);
    return true;
  };
  const write = () => {
    const draft = parseChallenge(input, [...Object.keys(history), ...KNOWN]);
    if (!draft) { toast.error("Escribe tu reto, por ejemplo «100 kg en press banca»."); return; }
    if (add(draft)) setInput("");
  };
  return (
    <section aria-label="Tus retos" className="mb-8">
      <h3 className="mb-3 type-title3">Tus retos</h3>
      {open.length > 0 && (
        <ul className="surface-card mb-3 px-4">
          {open.map((c, i) => {
            const value = challengeValue(c, history), progress = value / c.target;
            return (
              <li key={c.id} className={cn("flex items-center gap-3 py-3.5", i > 0 && "sep-t")}>
                <MedalArt item={challengeMedal(c)} progress={progress} className="h-16 w-16 shrink-0" />
                <span className="min-w-0 flex-1">
                  <span className="block type-body font-semibold">{c.title}</span>
                  {c.kind !== "manual" && <GoalBar progress={progress} className="my-1.5" />}
                  <span className="block type-footnote tabular-nums text-muted-foreground">{challengeProgress(c, value)}</span>
                  {c.kind === "manual" && (
                    <Button type="button" variant="secondary" size="sm" className="mt-2" onClick={() => { void hapticNotify("success"); save(items.map((x) => (x.id === c.id ? { ...x, done: today } : x))); toast.success("Reto conseguido", { description: c.title }); }}>Lo he hecho</Button>
                  )}
                </span>
                <button type="button" aria-label={`Quitar «${c.title}»`} onClick={() => { if (window.confirm(`¿Quitar «${c.title}»?`)) save(items.filter((x) => x.id !== c.id)); }} className="-mr-2 flex h-11 w-9 shrink-0 items-center justify-center text-muted-foreground">
                  <X className="h-4 w-4" aria-hidden="true" />
                </button>
              </li>
            );
          })}
        </ul>
      )}
      {full ? <p className="px-1 type-footnote text-muted-foreground">Tienes {MAX_CHALLENGES} en marcha. Termina o quita uno para ponerte otro.</p> : (
        <div className="surface-card p-4">
          <form className="flex gap-2" onSubmit={(event) => { event.preventDefault(); write(); }}>
            <label htmlFor="new-challenge" className="sr-only">Tu reto</label>
            <input id="new-challenge" value={input} maxLength={60} onChange={(event) => setInput(event.target.value)} placeholder="100 kg en press banca" autoComplete="off" className="h-12 min-w-0 flex-1 rounded-[14px] bg-secondary px-4 type-body placeholder:text-muted-foreground" />
            <Button type="submit" variant="secondary" className="h-12 px-5" disabled={input.trim().length < 3}>Añadir</Button>
          </form>
          {ideas.length > 0 && (
            <>
              <p className="mb-1 mt-4 type-footnote text-muted-foreground">Para ti, por lo que entrenas</p>
              <ul>
                {ideas.map((idea, i) => (
                  <li key={idea.title} className={cn(i > 0 && "sep-t")}>
                    <button type="button" onClick={() => add(idea)} className="flex w-full items-center gap-3 py-2.5 text-left active:opacity-60">
                      <MedalArt item={challengeMedal({ ...idea, id: idea.title })} progress={0} className="h-14 w-14 shrink-0" />
                      <span className="min-w-0 flex-1 type-body">{idea.title}</span>
                      <Plus className="h-5 w-5 shrink-0" strokeWidth={2} aria-hidden="true" />
                    </button>
                  </li>
                ))}
              </ul>
            </>
          )}
        </div>
      )}
    </section>
  );
}
