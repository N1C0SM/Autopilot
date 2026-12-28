import { Dumbbell, Flame, Trophy, Weight } from "lucide-react";
import { ACHIEVEMENTS, achievementBadge, achievementValue, type HabitAchievement, type HabitStats } from "@/shared/lib/habit";
import { groupedInt } from "@/shared/lib/workoutSummaryFormat";
import { cn } from "@/shared/lib/utils";

const ICONS = { sessions: Dumbbell, volume: Weight, streak: Flame, level: Trophy };

/** El oro de las medallas y de las fichas de Progreso. */
export const MEDAL_GOLD = "bg-[linear-gradient(135deg,#E8CA82,#C6A15B_50%,#8C6B30)] text-black/80";

/** Medalla de Autopilot: moneda dorada con su cifra; pendiente, gris con el avance en el borde. */
export function Medal({ item, progress, small = false }: { item: HabitAchievement; progress: number; small?: boolean }) {
  const Icon = ICONS[item.kind];
  const done = progress >= 1;
  return (
    <span
      aria-hidden="true"
      className={cn("relative flex shrink-0 flex-col items-center justify-center gap-0.5 rounded-full", small ? "h-[54px] w-[54px]" : "h-[88px] w-[88px]", done ? MEDAL_GOLD : "bg-secondary text-muted-foreground")}
    >
      {done
        ? <span className={cn("absolute rounded-full border-black/20", small ? "inset-1.5 border" : "inset-2 border-2")} />
        : (
          <svg viewBox="0 0 88 88" className="absolute inset-0 -rotate-90">
            <circle cx="44" cy="44" r="42" fill="none" strokeWidth="4" className="stroke-foreground/10" />
            {progress > 0 && <circle cx="44" cy="44" r="42" fill="none" strokeWidth="4" strokeLinecap="round" pathLength={1} strokeDasharray={`${progress} 1`} className="stroke-primary" />}
          </svg>
        )}
      <Icon className={small ? "h-3.5 w-3.5" : "h-[18px] w-[18px]"} strokeWidth={2.25} />
      <span className={cn("type-figure leading-none", small ? "text-[15px]" : "text-[21px]")}>{achievementBadge(item)}</span>
    </span>
  );
}

/** Todos los logros a la vista: los conseguidos en dorado y los demás apagados, con lo que falta. */
export function AchievementsGrid({ stats }: { stats: HabitStats }) {
  return (
    <ul className="grid grid-cols-3 gap-x-3 gap-y-6 pt-2">
      {ACHIEVEMENTS.map((item) => {
        const value = achievementValue(item, stats);
        const done = value >= item.target;
        const pending = item.kind === "level" ? item.detail : `${groupedInt(Math.floor(value))} de ${groupedInt(item.target)}${item.kind === "volume" ? " kg" : ""}`;
        return (
          <li key={item.id} className="flex min-w-0 flex-col items-center text-center">
            <Medal item={item} progress={Math.min(1, value / item.target)} />
            <span className={cn("mt-2 type-subhead font-semibold leading-tight", !done && "text-muted-foreground")}>{item.title}</span>
            <span className="mt-0.5 type-footnote text-muted-foreground">{done ? item.detail : pending}</span>
            <span className="sr-only">{done ? "Conseguido" : "Pendiente"}</span>
          </li>
        );
      })}
    </ul>
  );
}
