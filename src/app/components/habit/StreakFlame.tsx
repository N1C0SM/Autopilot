import { useEffect, useMemo, useState } from "react";
import { Flame, Snowflake } from "lucide-react";
import ResponsiveSheet from "@/app/components/dashboard/ResponsiveSheet";
import { Button } from "@/shared/components/ui/button";
import { supabase } from "@/shared/integrations/supabase/client";
import { addDays, habitStreak, toYmd, type HabitStreak } from "@/shared/lib/habit";
import { hapticSelection } from "@/shared/lib/native";
import { readScreen, writeScreen } from "@/shared/lib/screenCache";
import { cn } from "@/shared/lib/utils";

const CACHE = "habit-days";
const MILESTONES = [1, 2, 4, 8, 12, 16, 26, 52];
const LETTERS = ["L", "M", "X", "J", "V", "S", "D"];
const weeksText = (n: number) => (n === 1 ? "semana" : "semanas");

const message = (streak: HabitStreak) => {
  if (streak.weeks === 0) return { title: "Enciende tu racha", body: "Entrena esta semana y empieza a sumar semanas seguidas." };
  if (streak.trainedThisWeek) return { title: "Racha a salvo esta semana", body: `Vuelve la semana que viene para llegar a ${streak.weeks + 1}.` };
  return streak.freezeAvailable
    ? { title: "Aún no has entrenado esta semana", body: "Un solo entreno basta. Si no puedes, el comodín de este mes salva tu racha." }
    : { title: "Tu racha está en peligro", body: "Ya has usado el comodín de este mes. Entrena antes de que acabe el domingo." };
};

/** La llama de Hoy y su hoja, como `StreakFlameButton` y `StreakSheet` en la app. */
export function StreakFlame({ userId, trainedDates }: { userId: string; trainedDates: string[] }) {
  const [days, setDays] = useState<string[]>(() => readScreen<string[]>(userId, CACHE) ?? []);
  const [open, setOpen] = useState(false);

  useEffect(() => {
    let active = true;
    const since = toYmd(addDays(-370, new Date()));
    void supabase.from("day_completions").select("completed_at").eq("user_id", userId).gte("completed_at", since)
      .order("completed_at", { ascending: false }).limit(1000)
      .then(({ data, error }) => {
        if (!active || error || !data) return;
        const next = [...new Set(data.map((row) => String(row.completed_at).slice(0, 10)))];
        writeScreen(userId, CACHE, next);
        setDays(next);
      });
    return () => { active = false; };
  }, [userId]);

  const all = useMemo(() => new Set([...days, ...trainedDates]), [days, trainedDates]);
  const streak = useMemo(() => habitStreak(all), [all]);
  const today = new Date();
  const monday = addDays(-((today.getDay() + 6) % 7), today);
  const atRisk = streak.weeks > 0 && !streak.trainedThisWeek;
  const next = MILESTONES.find((m) => m > streak.weeks) ?? streak.weeks + 4;
  const text = message(streak);

  return (
    <>
      <button
        type="button"
        onClick={() => { void hapticSelection(); setOpen(true); }}
        aria-label={`Racha de ${streak.weeks} ${weeksText(streak.weeks)}${atRisk ? ". Aún no has entrenado esta semana" : ""}`}
        className="flex min-h-11 shrink-0 items-center"
      >
        <span className={cn("flex h-9 items-center gap-1.5 rounded-full bg-card px-3", atRisk && "ring-1 ring-primary/50")}>
          <Flame className={cn("h-[18px] w-[18px]", streak.trainedThisWeek ? "fill-primary text-primary" : "text-muted-foreground")} aria-hidden="true" />
          <span className={cn("type-figure text-[20px] leading-none tabular-nums", streak.trainedThisWeek && "text-primary")}>{streak.weeks}</span>
        </span>
      </button>
      <ResponsiveSheet open={open} onOpenChange={setOpen} title="Tu racha" footer={
        <Button size="lg" className="w-full" onClick={() => setOpen(false)}>{streak.trainedThisWeek ? "Seguir así" : "Vamos a entrenar"}</Button>
      }>
        <div className="flex flex-col gap-4 overflow-y-auto pb-4">
          <div className="flex items-center justify-between">
            <p>
              <span className={cn("block type-figure text-[88px] leading-none tabular-nums", streak.trainedThisWeek && "text-primary")}>{streak.weeks}</span>
              <span className="type-headline text-muted-foreground">{streak.weeks === 1 ? "semana seguida" : "semanas seguidas"}</span>
            </p>
            <Flame className={cn("h-24 w-24", streak.trainedThisWeek ? "fill-primary text-primary" : "text-muted-foreground/50")} strokeWidth={1.25} aria-hidden="true" />
          </div>
          <ol aria-label="Esta semana" className="grid grid-cols-7 gap-1.5 rounded-card bg-secondary p-3.5">
            {LETTERS.map((letter, i) => {
              const key = toYmd(addDays(i, monday));
              const done = all.has(key);
              return (
                <li key={key} className="flex flex-col items-center gap-1.5" aria-label={`${letter}: ${done ? "entrenado" : "sin entreno"}`}>
                  <span className={cn("type-footnote font-semibold", key === toYmd(today) ? "text-primary" : "text-muted-foreground")}>{letter}</span>
                  <span className={cn("flex h-9 w-9 items-center justify-center rounded-full", done ? "bg-primary/20" : "bg-foreground/[0.06]", key === toYmd(today) && "ring-[1.5px] ring-primary")}>
                    {done && <Flame className="h-4 w-4 fill-primary text-primary" aria-hidden="true" />}
                  </span>
                </li>
              );
            })}
          </ol>
          <div className="rounded-card bg-secondary p-4">
            <p className="type-headline">{text.title}</p>
            <p className="mt-1 type-subhead text-muted-foreground">{text.body}</p>
            <p className="mt-4 flex justify-between type-footnote font-semibold"><span className="text-muted-foreground">Próximo hito</span><span className="tabular-nums text-primary">{next} {weeksText(next)}</span></p>
            <div aria-hidden="true" className="mt-2 h-1 overflow-hidden rounded-full bg-foreground/10"><div className="h-full rounded-full bg-primary" style={{ width: `${Math.round((streak.weeks / next) * 100)}%` }} /></div>
          </div>
          <p className="flex items-center gap-2 type-footnote text-muted-foreground">
            <Snowflake className="h-4 w-4 shrink-0" aria-hidden="true" />
            {streak.freezeAvailable ? "Tienes el comodín de este mes: salva una semana sin entrenar." : "Comodín de este mes usado. El próximo, el mes que viene."}
          </p>
        </div>
      </ResponsiveSheet>
    </>
  );
}
