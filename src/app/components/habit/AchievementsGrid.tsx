import { ACHIEVEMENTS, achievementValue, LEVELS, type HabitAchievement, type HabitStats } from "@/shared/lib/habit";
import { GoalBar } from "@/app/components/habit/Challenges";
import { MedalArt } from "@/app/components/habit/ProgressArt";
import { groupedInt } from "@/shared/lib/workoutSummaryFormat";
import { rewardLine, rewardOf } from "@/shared/lib/rewards";
import { cn } from "@/shared/lib/utils";
import { WorkoutStoryShare } from "@/app/components/dashboard/WorkoutStoryShare";
import ResponsiveSheet from "@/app/components/dashboard/ResponsiveSheet";
import { Button } from "@/shared/components/ui/button";
import { MedalReveal } from "@/app/components/habit/MedalReveal";
import { useState } from "react";

/** Lo que cuenta la tarjeta «Mi historia» (`WorkoutCard.story` en la app). */
const storyStats = (stats: HabitStats) => [
  { label: stats.sessions === 1 ? "entreno" : "entrenos", value: groupedInt(stats.sessions) },
  { label: "kg levantados", value: groupedInt(stats.volumeKg) },
  { label: stats.longestStreak === 1 ? "semana seguida" : "semanas seguidas", value: groupedInt(stats.longestStreak) },
];

/** Todos los logros: su medalla, cuánto llevas y su barra. Los retos conseguidos, los primeros. */
export function AchievementsGrid({ stats, won = [] }: { stats: HabitStats; won?: HabitAchievement[] }) {
  const [story, setStory] = useState(false);
  const [again, setAgain] = useState<HabitAchievement[]>([]);
  return (
    <section aria-label="Logros">
      <h3 className="mb-3 type-title3">Logros</h3>
      <ul className="surface-card px-4">
        {[...won, ...ACHIEVEMENTS].map((item, i) => {
          const value = won.includes(item) ? item.target : achievementValue(item, stats);
          const done = value >= item.target, progress = Math.min(1, value / item.target);
          const count = item.kind === "level" ? `Vas por ${LEVELS[Math.min(Math.max(stats.bestLevel, 0), LEVELS.length - 1)].name}` : `${groupedInt(Math.floor(value))} de ${groupedInt(item.target)}${item.kind === "volume" || item.id === "f_bestia" ? " kg" : ""}`;
          const reward = rewardOf(item.id);
          return (
            <li key={item.id} className={cn("flex items-center gap-3 py-3.5", i > 0 && "sep-t")}>
              {/* Una ganada se puede volver a ver. */}
              {done ? <button type="button" aria-label={`Ver la medalla ${item.title}`} onClick={() => setAgain([item])} className="shrink-0 transition-transform active:scale-95"><MedalArt item={item} progress={1} className="h-16 w-16" /></button> : <MedalArt item={item} progress={progress} className="h-16 w-16 shrink-0" />}
              <span className="min-w-0 flex-1">
                <span className="flex items-baseline justify-between gap-2"><span className="min-w-0 type-body font-semibold">{item.title}</span>{!done && item.target > 1 && <span className="shrink-0 type-footnote tabular-nums text-muted-foreground">{count}</span>}</span>
                <span className="block type-footnote text-muted-foreground">{item.detail}</span>
                {reward && <span className="block type-footnote font-semibold">{rewardLine(reward, done)}</span>}
                <GoalBar progress={progress} className="mt-2" />
                {done && reward?.kind === "card" && <Button type="button" variant="secondary" size="sm" className="mt-3" onClick={() => setStory(true)}>Ver mi tarjeta</Button>}
                <span className="sr-only">{done ? "Conseguido" : "Pendiente"}</span>
              </span>
            </li>
          );
        })}
      </ul>
      <MedalReveal items={again} onDone={() => setAgain([])} />
      <ResponsiveSheet open={story} onOpenChange={setStory} title="Mi historia">
        <div className="min-h-0 overflow-y-auto pb-6"><WorkoutStoryShare title="Mi historia" volumeKg={0} sets={0} exercises={0} muscles={[]} story={storyStats(stats)} /></div>
      </ResponsiveSheet>
    </section>
  );
}
