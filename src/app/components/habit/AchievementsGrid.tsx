import { Calendar, Crown, Dumbbell, Fish, Flame, Gem, Globe, Map as MapIcon, PartyPopper, Plane, Sun, Trophy, Undo2, Weight, Zap } from "lucide-react";
import { ACHIEVEMENTS, achievementBadge, achievementValue, LEVELS, type HabitAchievement, type HabitStats } from "@/shared/lib/habit";
import { GoalBar } from "@/app/components/habit/Challenges";
import { groupedInt } from "@/shared/lib/workoutSummaryFormat";
import { cn } from "@/shared/lib/utils";

const ICONS = { sessions: Dumbbell, volume: Weight, streak: Flame, level: Trophy, feat: Zap };
/** Los que tienen dibujo propio (`AchievementMedal.symbols` en la app). */
const OWN_ICONS: Record<string, typeof Zap> = {
  s100: Crown, v50: Plane, v100: Fish, v420: Globe, l4: Gem, f_lunes: Calendar, f_finde: Sun, f_vuelta: Undo2, f_bestia: Zap, f_explora: MapIcon, f_uvas: PartyPopper,
};

/** El oliva de las medallas. */
export const MEDAL_GOLD = "bg-[hsl(var(--brand))] text-black";

/** Medalla de Autopilot: moneda oliva con su cifra; pendiente, gris con el avance en el borde. */
export function Medal({ item, progress, small = false }: { item: HabitAchievement; progress: number; small?: boolean }) {
  const Icon = OWN_ICONS[item.id] ?? ICONS[item.kind];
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
            {progress > 0 && <circle cx="44" cy="44" r="42" fill="none" strokeWidth="4" strokeLinecap="round" pathLength={1} strokeDasharray={`${progress} 1`} className="stroke-[hsl(var(--brand))]" />}
          </svg>
        )}
      <Icon className={small ? "h-3.5 w-3.5" : "h-[18px] w-[18px]"} strokeWidth={2.25} />
      <span className={cn("type-figure leading-none", small ? (achievementBadge(item).length > 5 ? "text-[9px]" : achievementBadge(item).length > 4 ? "text-[12px]" : "text-[15px]") : "text-[21px]")}>{achievementBadge(item)}</span>
    </span>
  );
}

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
              <Medal item={item} progress={progress} small />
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
