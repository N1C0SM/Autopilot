import { ACHIEVEMENTS, achievementValue, LEVELS, type HabitAchievement, type HabitStats } from "@/shared/lib/habit";
import { GoalBar } from "@/app/components/habit/Challenges";
import { MedalArt } from "@/app/components/habit/ProgressArt";
import { groupedInt } from "@/shared/lib/workoutSummaryFormat";
import { cn } from "@/shared/lib/utils";

/** Todos los logros: su medalla, cuánto llevas y su barra. Los retos conseguidos, los primeros. */
export function AchievementsGrid({ stats, won = [] }: { stats: HabitStats; won?: HabitAchievement[] }) {
  return (
    <section aria-label="Logros">
      <h3 className="mb-3 type-title3">Logros</h3>
      <ul className="surface-card px-4">
        {[...won, ...ACHIEVEMENTS].map((item, i) => {
          const value = won.includes(item) ? item.target : achievementValue(item, stats);
          const done = value >= item.target, progress = Math.min(1, value / item.target);
          const count = item.kind === "level" ? `Vas por ${LEVELS[Math.min(Math.max(stats.bestLevel, 0), LEVELS.length - 1)].name}` : `${groupedInt(Math.floor(value))} de ${groupedInt(item.target)}${item.kind === "volume" || item.id === "f_bestia" ? " kg" : ""}`;
          return (
            <li key={item.id} className={cn("flex items-center gap-3 py-3.5", i > 0 && "sep-t")}>
              <MedalArt item={item} progress={progress} className="h-16 w-16 shrink-0" />
              <span className="min-w-0 flex-1">
                <span className="flex items-baseline justify-between gap-2"><span className="min-w-0 type-body font-semibold">{item.title}</span>{!done && item.target > 1 && <span className="shrink-0 type-footnote tabular-nums text-muted-foreground">{count}</span>}</span>
                <span className="block type-footnote text-muted-foreground">{item.detail}</span>
                <GoalBar progress={progress} className="mt-2" />
                <span className="sr-only">{done ? "Conseguido" : "Pendiente"}</span>
              </span>
            </li>
          );
        })}
      </ul>
    </section>
  );
}
