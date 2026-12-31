import { useEffect, useMemo, useState, type ReactNode } from "react";
import { toast } from "sonner";
import { hapticNotify, hapticSelection } from "@/shared/lib/native";
import { ACHIEVEMENTS, achievementValue, addDays, longestStreak, strengthLevel, unlockedAchievements, toYmd } from "@/shared/lib/habit";
import { muscleLoads, type MuscleLoad } from "@/shared/lib/muscleMapping";
import type { ExerciseHistoryEntry } from "@/shared/lib/workoutMetrics";
import { takeNewAchievements } from "@/app/components/habit/achievementsSeen";
import Challenges from "@/app/components/habit/Challenges";
import { useChallenges } from "@/app/components/habit/useChallenges";
import { challengeMedal, settleChallenges } from "@/shared/lib/challenges";
import { AchievementsGrid } from "@/app/components/habit/AchievementsGrid";
import { MedalArt, PlateArt } from "@/app/components/habit/ProgressArt";
import { ProgressPanel } from "@/app/components/progress/ProgressPanel";
import { cn } from "@/shared/lib/utils";
import MuscleRanks, { RankBadge, RankBody } from "@/app/components/habit/MuscleRanks";
import { muscleRanks, muscleSteps, overallRank, RANK_NAMES } from "@/shared/lib/muscleRanks";
import { publishRanks, useFriends } from "@/app/components/habit/Friends";
import { MuscleMapFigure } from "@/app/components/dashboard/MuscleMapFigure";
import ResponsiveSheet from "@/app/components/dashboard/ResponsiveSheet";

type Panel = "muscles" | "achievements" | "marks";
const TITLES: Record<Panel, string> = { muscles: "Músculos", achievements: "Logros", marks: "Mejores marcas" };

/** Lo demás de Progreso, en una sola lista: una fila por dato y su detalle en una hoja (como `HabitProgressSection` en la app). */
export function HabitProgressSection({ userId, history, mark, marks }: { /** Tu mejor marca, en su widget. */ mark?: { name: string; text: string }; /** Todas, en su hoja; cada una abre su evolución. */ marks?: () => ReactNode; userId: string; history: Record<string, ExerciseHistoryEntry[]> }) {
  const [panel, setPanel] = useState<Panel | null>(null);
  // Al cerrar, la hoja conserva su contenido mientras se va.
  const [shown, setShown] = useState<Panel | null>(null);
  useEffect(() => { if (panel) setShown(panel); }, [panel]);
  const friends = useFriends();
  const challenges = useChallenges(userId);
  const { unlocked, stats, empty } = useMemo(() => {
    const entries = Object.values(history).flatMap((list) =>
      list.map((e) => ({ day: e.date.slice(0, 10), volumeKg: e.volumeKg })));
    const days = new Set(entries.map((e) => e.day));
    const levels = Object.entries(history).flatMap(([name, list]) => {
      const marks = [...list].sort((a, b) => a.date.localeCompare(b.date)).flatMap((e) => (e.bestEstimated1RmKg === null ? [] : [e.bestEstimated1RmKg]));
      const level = marks.length > 1 ? strengthLevel(marks[0], Math.max(...marks)) : null;
      return level ? [{ name, sessions: marks.length, level }] : [];
    }).sort((a, b) => b.sessions - a.sessions || (a.name < b.name ? -1 : 1));
    const stats = {
      sessions: days.size,
      volumeKg: entries.reduce((sum, e) => sum + e.volumeKg, 0),
      longestStreak: longestStreak(days),
      bestLevel: Math.max(-1, ...levels.map((item) => item.level.index)),
    };
    const unlocked = unlockedAchievements(stats);
    return { unlocked, stats, empty: entries.length === 0 };
  }, [history]);

  useEffect(() => {
    if (empty) return;
    const fresh = takeNewAchievements(userId, unlocked.map((a) => a.id));
    const last = ACHIEVEMENTS.find((a) => a.id === fresh[fresh.length - 1]);
    if (!last) return;
    void hapticNotify("success");
    toast.success(`Logro desbloqueado: ${last.title}`, { description: last.detail });
  }, [userId, unlocked, empty]);

  // Los retos se dan por hechos solos en cuanto tus series lo dicen.
  useEffect(() => {
    if (empty) return;
    const { list, fresh } = settleChallenges(challenges.items, history, toYmd(new Date()));
    if (!fresh.length) return;
    challenges.save(list);
    void hapticNotify("success");
    toast.success("Reto conseguido", { description: fresh[fresh.length - 1].title });
  }, [challenges, history, empty]);
  const won = useMemo(() => challenges.items.filter((c) => c.done).reverse().map(challengeMedal), [challenges.items]);

  const loads = useMemo(() => muscleLoads(history, toYmd(addDays(-29, new Date()))), [history]);
  const ranks = useMemo(() => muscleRanks(history), [history]);
  const steps = useMemo(() => muscleSteps(history), [history]);
  const { username } = friends;
  useEffect(() => { if (username && Object.keys(ranks).length) publishRanks(ranks); }, [username, ranks]);
  const level = overallRank(ranks);
  const ranked = Object.entries(ranks).sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]));
  const worst = ranked[ranked.length - 1];
  // El logro que tienes más cerca: dice qué falta, no solo lo que ya está.
  const nextGoal = ACHIEVEMENTS.filter((item) => !unlocked.includes(item)).sort((a, b) => achievementValue(b, stats) / b.target - achievementValue(a, stats) / a.target)[0];
  const medal = won[0] ?? unlocked[unlocked.length - 1] ?? nextGoal;
  // «80 kg × 5» → «80» y «kg», grabados en el disco.
  const [, value = "", unit = ""] = mark?.text.match(/^([\d.,]+)\s*(\S+)/) ?? [];
  const plate = [value, unit];

  return (
    <>
      {/* Tu cuerpo, lo primero: cada músculo del color de su nivel y qué tienes mejor. */}
      {loads.length > 0 && (
        <ProgressPanel title="Músculos" onClick={() => setPanel("muscles")}>
          <span className="flex items-center gap-4">
            {level === null
              ? <><BodyPair loads={loads} className="h-[156px] shrink-0" /><MuscleBars loads={loads.slice(0, 4)} /></>
              : (
                <>
                  <span className="flex shrink-0 gap-1.5"><RankBody ranks={ranks} side="front" className="h-[190px]" /><RankBody ranks={ranks} side="back" className="h-[190px]" /></span>
                  <span className="block min-w-0 flex-1">
                    <span className="block truncate type-title2">{RANK_NAMES[level]}</span>
                    <span className="mt-2 block"><RankBadge level={level} size={96} /></span>
                    <span className="mt-4 block type-footnote text-muted-foreground">Lo más fuerte</span>
                    <span className="block truncate type-subhead font-semibold">{ranked[0][0]}</span>
                    {worst[1] < ranked[0][1] && <><span className="mt-2 block type-footnote text-muted-foreground">Por mejorar</span><span className="block truncate type-subhead font-semibold">{worst[0]}</span></>}
                  </span>
                </>
              )}
          </span>
        </ProgressPanel>
      )}
      {/* Tu marca en un disco y tu último logro en una medalla. Los amigos viven en tu perfil, con tu código. */}
      <div className="grid grid-cols-2 gap-3 lg:gap-4 lg:only:col-span-2">
        <Widget title="Mejores marcas" onClick={() => setPanel("marks")}>
          {mark ? (
            <>
              <PlateArt value={plate[0]} unit={plate[1]} className="mx-auto mb-3 h-[96px] w-[96px]" />
              <span className="block truncate type-headline tabular-nums">{mark.text}</span>
              <span className="mt-0.5 line-clamp-1 block type-footnote text-muted-foreground">{mark.name}</span>
            </>
          ) : <span className="mt-auto block type-footnote text-muted-foreground">Registra una serie con peso.</span>}
        </Widget>
        <Widget title="Logros" onClick={() => setPanel("achievements")}>
          {medal && <MedalArt item={medal} progress={won.includes(medal) ? 1 : Math.min(1, achievementValue(medal, stats) / medal.target)} className="mx-auto mb-3 h-[96px] w-[96px]" />}
          <span className="block type-headline tabular-nums">{unlocked.length + won.length} <span className="font-normal text-muted-foreground">de {ACHIEVEMENTS.length + won.length}</span></span>
          <span className="mt-0.5 line-clamp-1 block type-footnote text-muted-foreground">{nextGoal ? `Siguiente: ${nextGoal.title.toLowerCase()}` : "Todos conseguidos"}</span>
        </Widget>
      </div>
      <ResponsiveSheet open={panel !== null} onOpenChange={(open) => { if (!open) setPanel(null); }} title={shown ? TITLES[shown] : ""}>
        <div className="min-h-0 overflow-y-auto pb-6">
          {shown === "muscles" && <MuscleRanks ranks={ranks} steps={steps} social={friends} />}
          {shown === "achievements" && <><Challenges store={challenges} history={history} /><AchievementsGrid stats={stats} won={won} /></>}
          {shown === "marks" && marks?.()}
        </div>
      </ResponsiveSheet>
    </>
  );
}

/** Un widget cuadrado: título, dibujo y dato (`widget` en la app). */
const Widget = ({ title, onClick, children }: { title: string; onClick: () => void; children: ReactNode }) => (
  <button type="button" onClick={() => { void hapticSelection(); onClick(); }}
    className="surface-card flex min-h-[112px] min-w-0 flex-col p-4 text-left transition-opacity duration-150 active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
    <span className="mb-2 block truncate type-subhead text-muted-foreground">{title}</span>
    {children}
  </button>
);

/** El cuerpo por delante y por detrás; lo más trabajado, en pleno. */
const BodyPair = ({ loads, className }: { loads: MuscleLoad[]; className?: string }) => (
  <span aria-hidden="true" className={cn("flex justify-center gap-2 [&_svg]:h-full [&_svg]:w-auto", className)}>
    {(["front", "back"] as const).map((side) => (
      <MuscleMapFigure key={side} side={side} muscles={loads.map((l) => l.id)}
        intensityFor={(m) => `hsl(var(--brand) / ${(loads.find((l) => l.id === m)?.share ?? 0) >= 0.5 ? 1 : 0.5})`} />
    ))}
  </span>
);

/** Músculos con su barra, de más a menos trabajado. */
const MuscleBars = ({ loads }: { loads: MuscleLoad[] }) => (
  <span className="flex min-w-0 flex-1 flex-col gap-3.5">
    {loads.map(({ id, share }) => (
      <span key={id} className="block">
        <span className="block truncate type-subhead text-foreground">{id}</span>
        <span aria-hidden="true" className="mt-1.5 block h-[5px] overflow-hidden rounded-full bg-secondary">
          <span className={cn("block h-full rounded-full bg-foreground", share < 0.5 && "opacity-50")} style={{ width: `${Math.round(share * 100)}%` }} />
        </span>
      </span>
    ))}
  </span>
);
