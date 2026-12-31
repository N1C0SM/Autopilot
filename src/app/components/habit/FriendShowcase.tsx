import { useEffect, useState } from "react";
import { ChevronDown } from "lucide-react";
import { toast } from "sonner";
import { MedalArt } from "@/app/components/habit/ProgressArt";
import { RoutinePhoto } from "@/app/components/session/SessionCover";
import { Button } from "@/shared/components/ui/button";
import { CLAIM_ANSWERS, claimFriendRoutine, hiddenLine, loadFriendShowcase, type FriendShowcase as Showcase } from "@/shared/lib/friendShowcase";
import { ACHIEVEMENTS } from "@/shared/lib/habit";
import { hapticNotify, hapticSelection, hapticTap } from "@/shared/lib/native";
import { cn } from "@/shared/lib/utils";

/** Las medallas y las rutinas que enseña un amigo, bajo la comparación (`FriendShowcaseView` en la app). */
export default function FriendShowcase({ id, name }: { id: string; name: string }) {
  const [show, setShow] = useState<Showcase | null>(null);
  const [open, setOpen] = useState<string | null>(null);
  const [taken, setTaken] = useState<string[]>([]);
  useEffect(() => { let on = true; setShow(null); void loadFriendShowcase(id).then((value) => { if (on) setShow(value); }); return () => { on = false; }; }, [id]);
  if (!show) return null;
  const medals = ACHIEVEMENTS.filter((item) => show.medals?.includes(item.id)), hidden = hiddenLine(name, show);
  const take = async (key: string) => {
    void hapticTap();
    setTaken((list) => [...list, key]);
    const answer = await claimFriendRoutine(id, key), good = answer === "added" || answer === "have";
    void hapticNotify(good ? "success" : "error");
    if (good) toast.success(CLAIM_ANSWERS[answer]); else { setTaken((list) => list.filter((item) => item !== key)); toast.error(CLAIM_ANSWERS[answer]); }
  };
  return (
    <div className="mt-8 space-y-8 animate-in fade-in">
      {show.medals && (
        <section aria-label={`Medallas de ${name}`}>
          <h3 className="mb-3 flex items-baseline justify-between type-title3">Sus medallas<span className="type-subhead font-normal tabular-nums text-muted-foreground">{medals.length} de {ACHIEVEMENTS.length}</span></h3>
          {medals.length === 0 ? <p className="type-subhead text-muted-foreground">Aún no tiene ninguna.</p> : (
            <ul className="surface-card grid grid-cols-3 gap-x-2 gap-y-4 px-3 py-4">
              {medals.map((item) => <li key={item.id} className="flex flex-col items-center gap-1.5 text-center"><MedalArt item={item} progress={1} className="h-16 w-16" /><span className="type-footnote font-semibold">{item.title}</span></li>)}
            </ul>
          )}
        </section>
      )}
      {show.routines && (
        <section aria-label={`Rutinas de ${name}`}>
          <h3 className="mb-3 type-title3">Sus rutinas</h3>
          {show.routines.length === 0 ? <p className="type-subhead text-muted-foreground">Aún no tiene ninguna.</p> : (
            <ul className="space-y-3">
              {show.routines.map((routine) => (
                <li key={routine.key} className="surface-card overflow-hidden">
                  <RoutinePhoto url={routine.cover_url} days={routine.days} className="h-[128px]" />
                  <button type="button" aria-expanded={open === routine.key} onClick={() => { void hapticSelection(); setOpen(open === routine.key ? null : routine.key); }} className="flex w-full items-center gap-3 px-4 py-3 text-left active:opacity-60">
                    <span className="min-w-0 flex-1"><span className="block truncate type-headline">{routine.name}</span><span className="block truncate type-subhead text-muted-foreground">{`${routine.days.length} ${routine.days.length === 1 ? "sesión" : "sesiones"}`}</span></span>
                    <ChevronDown aria-hidden="true" strokeWidth={2.5} className={cn("h-4 w-4 shrink-0 text-muted-foreground/60 transition-transform motion-reduce:transition-none", open === routine.key && "rotate-180")} />
                  </button>
                  {open === routine.key && (
                    <div className="px-4 pb-4 animate-in fade-in">
                      <ul>
                        {routine.days.map((day, i) => (
                          <li key={i} className="sep-t py-3"><p className="type-subhead font-semibold">{day.day_title || `Sesión ${i + 1}`}</p><p className="mt-0.5 type-footnote text-muted-foreground">{(day.exercises ?? []).map((exercise) => exercise.name).join(", ")}</p></li>
                        ))}
                      </ul>
                      <Button type="button" className="mt-1 h-11 w-full" disabled={taken.includes(routine.key)} onClick={() => void take(routine.key)}>{taken.includes(routine.key) ? "Te espera en Entreno" : "Quedármela"}</Button>
                    </div>
                  )}
                </li>
              ))}
            </ul>
          )}
        </section>
      )}
      {hidden && <p className="px-1 type-footnote text-muted-foreground">{hidden}</p>}
    </div>
  );
}
