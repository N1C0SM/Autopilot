import { useEffect, useMemo, useState } from "react";
import { Flame, Snowflake } from "lucide-react";
import ResponsiveSheet from "@/app/components/dashboard/ResponsiveSheet";
import WorkoutCalendar from "@/app/components/dashboard/WorkoutCalendar";
import { calendarPlans } from "@/shared/lib/recentSessions";
import type { DayPlan } from "@/shared/types/training";
import { Button } from "@/shared/components/ui/button";
import { supabase } from "@/shared/integrations/supabase/client";
import { StreakSummary } from "@/app/components/habit/StreakSummary";
import { addDays, habitStreak, streakPath, toYmd } from "@/shared/lib/habit";
import { hapticSelection } from "@/shared/lib/native";
import { readScreen, writeScreen } from "@/shared/lib/screenCache";
import { cn } from "@/shared/lib/utils";

/** Días de la racha: Hoy los guarda y Progreso los lee, para que digan lo mismo. */
export const HABIT_DAYS_CACHE = "habit-days";
const weeksText = (n: number) => (n === 1 ? "semana" : "semanas");

/** La próxima meta: el camino de la racha con sus llamas, la siguiente a medio encender (`StreakMilestones` en la app). */
const StreakMilestones = ({ weeks, freeze }: { weeks: number; freeze: boolean }) => {
  const { got, next, stops, progress } = streakPath(weeks), left = next - weeks;
  return (
    <section aria-label="Tu próxima meta" className="rounded-card bg-card p-4">
      <p className="type-headline">{left === 1 ? "Te falta 1 semana" : `Te faltan ${left} semanas`}</p>
      <p className="type-subhead text-muted-foreground">{next === 1 ? "para encender tu racha" : `para llegar a ${next} seguidas`}</p>
      <ol className="mt-5 flex items-start">
        {stops.map((stop, i) => {
          const done = stop <= weeks, now = stop === next;
          // El anillo del próximo se llena con las semanas que llevas desde el último.
          const ring = `conic-gradient(hsl(var(--data-flame)) ${Math.max(progress, 0.04) * 360}deg, hsl(var(--foreground) / 0.12) 0)`;
          return (
            <li key={stop} aria-label={`${stop} ${weeksText(stop)}${done ? ", conseguido" : now ? ", el próximo" : ""}`} className="relative flex flex-1 flex-col items-center">
              {i > 0 && <span aria-hidden="true" className={cn("absolute right-1/2 top-7 h-[3px] w-full", stops[i - 1] === got && now ? "bg-[hsl(var(--data-flame))]" : "bg-foreground/10")} />}
              <span className="relative flex h-14 items-center justify-center">
                <span className={cn("flex items-center justify-center rounded-full", now ? "h-14 w-14 p-1" : "h-10 w-10", done && "bg-[hsl(var(--data-flame))]", !done && !now && "bg-card shadow-[inset_0_0_0_2px_hsl(var(--foreground)/0.12)]")} style={now ? { background: ring } : undefined}>
                  {now
                    ? <span className="flex h-full w-full items-center justify-center rounded-full bg-card"><Flame className="h-6 w-6 fill-[hsl(var(--data-flame))] text-[hsl(var(--data-flame))]" aria-hidden="true" /></span>
                    : <Flame className={cn("h-[18px] w-[18px]", done ? "fill-white text-white" : "text-muted-foreground/60")} aria-hidden="true" />}
                </span>
              </span>
              <span className={cn("mt-1.5 tabular-nums", now ? "type-headline" : "type-subhead text-muted-foreground")}>{stop}</span>
            </li>
          );
        })}
      </ol>
      <p className="mt-4 flex items-center gap-2 border-t border-foreground/10 pt-3 type-footnote text-muted-foreground">
        <Snowflake className={cn("h-4 w-4 shrink-0", !freeze && "opacity-40")} aria-hidden="true" />
        {freeze ? "Comodín listo: salva una semana sin entrenar." : "Comodín usado. Vuelve el mes que viene."}
      </p>
    </section>
  );
};

/** La llama de Hoy y su hoja, como `StreakFlameButton` y `StreakSheet` en la app. */
export function StreakFlame({ userId, trainedDates, plans }: { userId: string; trainedDates: string[]; plans: DayPlan[] }) {
  const [days, setDays] = useState<string[]>(() => readScreen<string[]>(userId, HABIT_DAYS_CACHE) ?? []);
  const [open, setOpen] = useState(false);

  useEffect(() => {
    let active = true;
    const since = toYmd(addDays(-370, new Date()));
    void supabase.from("day_completions").select("completed_at").eq("user_id", userId).gte("completed_at", since)
      .order("completed_at", { ascending: false }).limit(1000)
      .then(({ data, error }) => {
        if (!active || error || !data) return;
        const next = [...new Set(data.map((row) => String(row.completed_at).slice(0, 10)))];
        writeScreen(userId, HABIT_DAYS_CACHE, next);
        setDays(next);
      });
    return () => { active = false; };
  }, [userId]);

  const all = useMemo(() => new Set([...days, ...trainedDates]), [days, trainedDates]);
  const streak = useMemo(() => habitStreak(all), [all]);
  const sessions = useMemo(() => calendarPlans(plans), [plans]);
  const atRisk = streak.weeks > 0 && !streak.trainedThisWeek;

  return (
    <>
      <button
        type="button"
        data-tour="streak"
        onClick={() => { void hapticSelection(); setOpen(true); }}
        aria-label={`Racha de ${streak.weeks} ${weeksText(streak.weeks)}${atRisk ? ". Aún no has entrenado esta semana" : ""}`}
        className="flex min-h-11 shrink-0 items-center rounded-full focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
      >
        <span className={cn("flex h-9 items-center gap-1.5 rounded-full bg-card px-3 max-md:h-11 max-md:px-4")}>
          <Flame className={cn("h-[18px] w-[18px]", streak.trainedThisWeek ? "fill-[hsl(var(--data-flame))] text-[hsl(var(--data-flame))]" : "text-muted-foreground")} aria-hidden="true" />
          <span className={cn("type-headline leading-none tabular-nums")}>{streak.weeks}</span>
        </span>
      </button>
      <ResponsiveSheet open={open} onOpenChange={setOpen} title="Tu racha" hideTitle footer={
        <Button size="lg" className="w-full" onClick={() => setOpen(false)}>{streak.trainedThisWeek ? "Listo" : "Vamos a entrenar"}</Button>
      }>
        <div className="flex flex-col gap-4 overflow-y-auto pb-4">
          <div className="rounded-sheet bg-card p-4"><StreakSummary days={all}><WorkoutCalendar userId={userId} plans={sessions} known={all} refreshKey={trainedDates.join("|")} /></StreakSummary></div>
          <StreakMilestones weeks={streak.weeks} freeze={streak.freezeAvailable} />
        </div>
      </ResponsiveSheet>
    </>
  );
}
