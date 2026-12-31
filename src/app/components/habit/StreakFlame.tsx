import { useEffect, useMemo, useState } from "react";
import { Flame } from "lucide-react";
import ResponsiveSheet from "@/app/components/dashboard/ResponsiveSheet";
import WorkoutCalendar from "@/app/components/dashboard/WorkoutCalendar";
import { calendarPlans } from "@/shared/lib/recentSessions";
import type { DayPlan } from "@/shared/types/training";
import { Button } from "@/shared/components/ui/button";
import { supabase } from "@/shared/integrations/supabase/client";
import { StreakSummary } from "@/app/components/habit/StreakSummary";
import { addDays, habitStreak, toYmd } from "@/shared/lib/habit";
import { hapticSelection } from "@/shared/lib/native";
import { readScreen, writeScreen } from "@/shared/lib/screenCache";
import { cn } from "@/shared/lib/utils";

/** Días de la racha: Hoy los guarda y Progreso los lee, para que digan lo mismo. */
export const HABIT_DAYS_CACHE = "habit-days";
const MILESTONES = [1, 2, 4, 8, 12, 16, 26, 52];
const weeksText = (n: number) => (n === 1 ? "semana" : "semanas");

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
  const next = MILESTONES.find((m) => m > streak.weeks) ?? streak.weeks + 4;

  return (
    <>
      <button
        type="button"
        data-tour="streak"
        onClick={() => { void hapticSelection(); setOpen(true); }}
        aria-label={`Racha de ${streak.weeks} ${weeksText(streak.weeks)}${atRisk ? ". Aún no has entrenado esta semana" : ""}`}
        className="flex min-h-11 shrink-0 items-center"
      >
        <span className={cn("flex h-9 items-center gap-1.5 rounded-full bg-card px-3", atRisk && "ring-1 ring-primary/50")}>
          <Flame className={cn("h-[18px] w-[18px]", streak.trainedThisWeek ? "fill-[hsl(var(--data-flame))] text-[hsl(var(--data-flame))]" : "text-muted-foreground")} aria-hidden="true" />
          <span className={cn("type-figure text-[20px] leading-none tabular-nums", streak.trainedThisWeek && "text-primary")}>{streak.weeks}</span>
        </span>
      </button>
      <ResponsiveSheet open={open} onOpenChange={setOpen} title="Tu racha" footer={
        <Button size="lg" className="w-full" onClick={() => setOpen(false)}>{streak.trainedThisWeek ? "Listo" : "Vamos a entrenar"}</Button>
      }>
        <div className="flex flex-col gap-4 overflow-y-auto pb-4">
          <StreakSummary days={all}><WorkoutCalendar userId={userId} plans={sessions} known={all} refreshKey={trainedDates.join("|")} /></StreakSummary>
          <div className="rounded-card bg-secondary p-4">
            <p className="flex items-baseline justify-between gap-3"><span className="type-headline">Próximo hito</span><span className="type-subhead tabular-nums text-muted-foreground">{next} {weeksText(next)}</span></p>
            <div aria-hidden="true" className="mt-3 h-1 overflow-hidden rounded-full bg-foreground/10"><div className="h-full rounded-full bg-primary" style={{ width: `${Math.round((streak.weeks / next) * 100)}%` }} /></div>
            <p className="mt-3 type-footnote text-muted-foreground">
              {streak.freezeAvailable ? "Tienes el comodín de este mes: salva una semana sin entrenar." : "Comodín de este mes usado. El próximo, el mes que viene."}
            </p>
          </div>
        </div>
      </ResponsiveSheet>
    </>
  );
}
