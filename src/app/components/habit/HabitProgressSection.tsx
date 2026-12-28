import { useEffect, useMemo, useState } from "react";
import { ChevronRight, Share } from "lucide-react";
import { toast } from "sonner";
import { Button } from "@/shared/components/ui/button";
import { hapticNotify, hapticSelection, shareFileOrImage } from "@/shared/lib/native";
import {
  ACHIEVEMENTS, achievementValue, addDays, longestStreak, strengthLevel, unlockedAchievements, weeklyRecap,
  type HabitEntry, type StrengthLevel, type WeeklyRecap,
} from "@/shared/lib/habit";
import { musclesForExercise } from "@/shared/lib/muscleMapping";
import { STORY } from "@/shared/lib/shareStory";
import { centerText, createStoryCanvas, drawBackdrop, drawCapsule, drawHeroFigure, drawSignature, drawStats, exportStory, loadStoryFonts, STORY_INK } from "@/shared/lib/storyCanvas";
import type { ExerciseHistoryEntry, TrainingOverview } from "@/shared/lib/workoutMetrics";
import { groupedInt, kgText } from "@/shared/lib/workoutSummaryFormat";
import { AchievementsGrid, Medal } from "@/app/components/habit/AchievementsGrid";
import { ProgressRow } from "@/app/components/progress/ProgressRow";
import { cn } from "@/shared/lib/utils";
import { FriendsPanel, useFriends } from "@/app/components/habit/Friends";
import ResponsiveSheet from "@/app/components/dashboard/ResponsiveSheet";

type Panel = "week" | "levels" | "achievements" | "friends";
const TITLES: Record<Panel, string> = { week: "Tu semana", levels: "Niveles de fuerza", achievements: "Logros", friends: "Amigos" };

const seenKey = (userId: string) => `autopilot:achievements-seen:${userId}`;
/** Los nuevos desde la última vez; la primera vez no se anuncia lo que ya se tenía. */
function takeNewAchievements(userId: string, ids: string[]): string[] {
  try {
    const raw = localStorage.getItem(seenKey(userId));
    const seen = new Set<string>(raw ? JSON.parse(raw) as string[] : []);
    localStorage.setItem(seenKey(userId), JSON.stringify([...new Set([...seen, ...ids])]));
    return raw === null ? [] : ids.filter((id) => !seen.has(id));
  } catch { return []; }
}

const sessionsLabel = (n: number) => (n === 1 ? "entreno" : "entrenos");
const weekTitle = (monday: string) => {
  const [y, m, d] = monday.split("-").map(Number);
  const start = new Date(y, m - 1, d, 12);
  const text = (date: Date) => date.toLocaleDateString("es-ES", { day: "numeric", month: "long" });
  return `Semana del ${text(start)} al ${text(addDays(6, start))}`;
};
const topMuscles = (exercises: string[]) => {
  const count = new Map<string, number>();
  exercises.forEach((name) => musclesForExercise(name).primary.forEach((m) => count.set(m, (count.get(m) ?? 0) + 1)));
  return [...count].sort((a, b) => b[1] - a[1] || (a[0] < b[0] ? -1 : 1)).slice(0, 3).map(([m]) => m).join(", ");
};

async function shareWeek(recap: WeeklyRecap, gain: number) {
  await loadStoryFonts();
  const { canvas, ctx } = createStoryCanvas();
  const ink = STORY_INK.dark;
  const hasKg = recap.volumeKg > 0;
  drawBackdrop(ctx, ink);
  centerText(ctx, "Mi semana", STORY.title, 700, 76, 48, ink.primary);
  centerText(ctx, weekTitle(recap.monday), STORY.subtitle, 500, 38, 28, ink.secondary);
  drawHeroFigure(ctx, groupedInt(hasKg ? recap.volumeKg : recap.sessions), hasKg ? "kg" : sessionsLabel(recap.sessions), STORY.hero, STORY.heroSize, ink);
  if (gain > 0) drawCapsule(ctx, `+${groupedInt(gain)} kg más que la anterior`, STORY.highlight, ink);
  drawStats(ctx, [
    [String(recap.sessions), sessionsLabel(recap.sessions)],
    ...(recap.records.length ? [[String(recap.records.length), recap.records.length === 1 ? "récord" : "récords"] as [string, string]] : []),
  ], ink);
  drawSignature(ctx, ink);
  await shareFileOrImage({ blob: await exportStory(canvas), filename: "autopilot-semana.png", title: "Mi semana en Autopilot" });
}

/** Los datos de Progreso en una sola lista y, debajo, los logros; el detalle, en su hoja (como `HabitProgressSection` en la app). */
export function HabitProgressSection({ userId, history, weeks }: { userId: string; history: Record<string, ExerciseHistoryEntry[]>; weeks: TrainingOverview["weeks"] }) {
  const [sharing, setSharing] = useState(false);
  const [panel, setPanel] = useState<Panel | null>(null);
  // Al cerrar, la hoja conserva su contenido mientras se va.
  const [shown, setShown] = useState<Panel | null>(null);
  useEffect(() => { if (panel) setShown(panel); }, [panel]);
  const friends = useFriends();
  const { recap, levels, unlocked, stats, empty } = useMemo(() => {
    const entries: HabitEntry[] = Object.entries(history).flatMap(([exercise, list]) =>
      list.map((e) => ({ exercise, day: e.date.slice(0, 10), volumeKg: e.volumeKg, best1Rm: e.bestEstimated1RmKg })));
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
    return { recap: weeklyRecap(entries), levels: levels.slice(0, 5), unlocked, stats, empty: entries.length === 0 };
  }, [history]);

  useEffect(() => {
    if (empty) return;
    const fresh = takeNewAchievements(userId, unlocked.map((a) => a.id));
    const last = ACHIEVEMENTS.find((a) => a.id === fresh[fresh.length - 1]);
    if (!last) return;
    void hapticNotify("success");
    toast.success(`Logro desbloqueado: ${last.title}`, { description: last.detail });
  }, [userId, unlocked, empty]);

  const gain = recap && recap.previousVolumeKg > 0 ? recap.volumeKg - recap.previousVolumeKg : 0;
  const topLevel = levels.reduce<(typeof levels)[number] | null>((top, item) => (!top || item.level.index > top.level.index ? item : top), null);
  const muscles = recap ? topMuscles(recap.exercises) : "";

  // Los dos últimos conseguidos y los más cercanos; el resto, al tocar.
  const done = unlocked.slice(-2).reverse();
  const highlights = [
    ...done.map((item) => ({ item, progress: 1 })),
    ...ACHIEVEMENTS.filter((item) => !unlocked.some((a) => a.id === item.id))
      .map((item) => ({ item, progress: Math.max(0, achievementValue(item, stats) / item.target) }))
      .sort((a, b) => b.progress - a.progress).slice(0, 4 - done.length),
  ];

  return (
    <>
      <div className="surface-card shrink-0 px-5" role="group" aria-label="Tus datos">
        <ProgressRow title="Entrenos" value={String(weeks[weeks.length - 1]?.sessions ?? 0)} unit="esta semana" bars={weeks.map((w) => w.sessions)} onClick={recap ? () => setPanel("week") : undefined} />
        {weeks.some((w) => w.volumeKg > 0) && <ProgressRow title="Volumen de 4 semanas" value={groupedInt(weeks.slice(-4).reduce((sum, w) => sum + w.volumeKg, 0))} unit="kg" bars={weeks.map((w) => w.volumeKg)} />}
        {topLevel && <ProgressRow title="Nivel de fuerza" value={topLevel.level.name} unit={topLevel.name} onClick={() => setPanel("levels")} />}
        {friends.code && <ProgressRow title="Amigos" value={friends.friends.length ? String(friends.friends.length) : "Invitar"} onClick={() => setPanel("friends")} />}
      </div>
      <button
        type="button"
        aria-label={`Logros: ${unlocked.length} de ${ACHIEVEMENTS.length}`}
        onClick={() => { void hapticSelection(); setPanel("achievements"); }}
        className="surface-card block w-full shrink-0 p-5 text-left transition-opacity duration-150 active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
      >
        <span className="flex items-center gap-2">
          <span className="flex-1 type-headline">Logros</span>
          <span className="type-subhead tabular-nums text-muted-foreground">{unlocked.length} de {ACHIEVEMENTS.length}</span>
          <ChevronRight className="h-4 w-4 text-muted-foreground/70" strokeWidth={2.5} aria-hidden="true" />
        </span>
        <span className="mt-4 grid grid-cols-4 gap-2">
          {highlights.map(({ item, progress }) => (
            <span key={item.id} className="flex min-w-0 flex-col items-center gap-2 text-center">
              <Medal item={item} progress={progress} small />
              <span className={cn("line-clamp-2 type-footnote", progress < 1 && "text-muted-foreground")}>{item.title}</span>
            </span>
          ))}
        </span>
      </button>
      <ResponsiveSheet open={panel !== null} onOpenChange={(open) => { if (!open) setPanel(null); }} title={shown ? TITLES[shown] : ""}>
        <div className="min-h-0 overflow-y-auto pb-6">
          {shown === "week" && recap && (
            <>
              <p className="type-footnote text-muted-foreground">{weekTitle(recap.monday)}</p>
              <p className="mt-3 flex items-baseline gap-1.5">
                <span className="type-figure text-[56px] leading-none">{groupedInt(recap.volumeKg > 0 ? recap.volumeKg : recap.sessions)}</span>
                <span className="type-title3 text-muted-foreground">{recap.volumeKg > 0 ? "kg" : sessionsLabel(recap.sessions)}</span>
              </p>
              {gain > 0 && <p className="mt-2 type-subhead font-semibold text-primary">+{groupedInt(gain)} kg más que la anterior</p>}
              {recap.volumeKg > 0 && <p className="mt-4 type-body">{recap.sessions} {sessionsLabel(recap.sessions)}</p>}
              {recap.records.length > 0 && (
                <p className="mt-1 type-body">{recap.records.length} {recap.records.length === 1 ? "récord" : "récords"}: {recap.records.slice(0, 2).join(", ")}</p>
              )}
              {muscles && <p className="mt-1 type-footnote text-muted-foreground">{muscles}</p>}
              <Button
                type="button" variant="secondary" size="lg" className="mt-6 w-full" disabled={sharing}
                onClick={() => {
                  setSharing(true);
                  shareWeek(recap, gain)
                    .catch((error: unknown) => {
                      if (!(error instanceof DOMException && error.name === "AbortError")) toast.error("No se pudo compartir. Inténtalo de nuevo.");
                    })
                    .finally(() => setSharing(false));
                }}
              >
                <Share className="h-4 w-4" aria-hidden="true" /> Compartir mi semana
              </Button>
            </>
          )}
          {shown === "levels" && (
            <>
              <ul>{levels.map(({ name, level }) => <LevelRow key={name} name={name} level={level} />)}</ul>
              <p className="mt-2 type-footnote text-muted-foreground">Según tu 1RM estimado frente a tu primera marca.</p>
            </>
          )}
          {shown === "achievements" && <AchievementsGrid stats={stats} />}
          {shown === "friends" && <FriendsPanel {...friends} />}
        </div>
      </ResponsiveSheet>
    </>
  );
}

const LevelRow = ({ name, level }: { name: string; level: StrengthLevel }) => (
  <li className="py-3">
    <div className="flex items-baseline justify-between gap-3">
      <span className="truncate type-body font-semibold">{name}</span>
      <span className="shrink-0 type-subhead font-bold text-primary">{level.name}</span>
    </div>
    <div aria-hidden="true" className="mt-2 h-1 overflow-hidden rounded-full bg-secondary">
      <div className="h-full rounded-full bg-primary" style={{ width: `${Math.round(level.progress * 100)}%` }} />
    </div>
    <p className="mt-2 type-footnote text-muted-foreground">
      {level.next ? `Te faltan ${kgText(level.remainingKg)} kg para ${level.next}` : "Nivel máximo"}
    </p>
  </li>
);
