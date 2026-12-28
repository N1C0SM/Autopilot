import { useEffect, useMemo, useState } from "react";
import { CalendarDays, Medal, Share, TrendingUp, Users } from "lucide-react";
import { toast } from "sonner";
import { Button } from "@/shared/components/ui/button";
import { hapticNotify, shareFileOrImage } from "@/shared/lib/native";
import {
  ACHIEVEMENTS, addDays, longestStreak, strengthLevel, unlockedAchievements, weeklyRecap,
  type HabitEntry, type StrengthLevel, type WeeklyRecap,
} from "@/shared/lib/habit";
import { musclesForExercise } from "@/shared/lib/muscleMapping";
import { STORY } from "@/shared/lib/shareStory";
import { centerText, createStoryCanvas, drawBackdrop, drawCapsule, drawHeroFigure, drawSignature, drawStats, exportStory, loadStoryFonts, STORY_INK } from "@/shared/lib/storyCanvas";
import type { ExerciseHistoryEntry } from "@/shared/lib/workoutMetrics";
import { groupedInt, kgText } from "@/shared/lib/workoutSummaryFormat";
import { FriendsPanel, useFriends } from "@/app/components/habit/Friends";
import ResponsiveSheet from "@/app/components/dashboard/ResponsiveSheet";
import { ListGroup, ListRow } from "@/shared/components/ui/list";

type Panel = "week" | "levels" | "achievements" | "friends";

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

/** Una fila por cosa y el detalle en su hoja: semana, niveles, logros y amigos (como `HabitProgressSection` en la app). */
export function HabitProgressSection({ userId, history }: { userId: string; history: Record<string, ExerciseHistoryEntry[]> }) {
  const [sharing, setSharing] = useState(false);
  const [panel, setPanel] = useState<Panel | null>(null);
  // Al cerrar, la hoja conserva su contenido mientras se va.
  const [shown, setShown] = useState<Panel | null>(null);
  useEffect(() => { if (panel) setShown(panel); }, [panel]);
  const friends = useFriends();
  const { recap, levels, unlocked, empty } = useMemo(() => {
    const entries: HabitEntry[] = Object.entries(history).flatMap(([exercise, list]) =>
      list.map((e) => ({ exercise, day: e.date.slice(0, 10), volumeKg: e.volumeKg, best1Rm: e.bestEstimated1RmKg })));
    const days = new Set(entries.map((e) => e.day));
    const levels = Object.entries(history).flatMap(([name, list]) => {
      const marks = [...list].sort((a, b) => a.date.localeCompare(b.date)).flatMap((e) => (e.bestEstimated1RmKg === null ? [] : [e.bestEstimated1RmKg]));
      const level = marks.length > 1 ? strengthLevel(marks[0], Math.max(...marks)) : null;
      return level ? [{ name, sessions: marks.length, level }] : [];
    }).sort((a, b) => b.sessions - a.sessions || (a.name < b.name ? -1 : 1));
    const unlocked = unlockedAchievements({
      sessions: days.size,
      volumeKg: entries.reduce((sum, e) => sum + e.volumeKg, 0),
      longestStreak: longestStreak(days),
      bestLevel: Math.max(-1, ...levels.map((item) => item.level.index)),
    });
    return { recap: weeklyRecap(entries), levels: levels.slice(0, 5), unlocked, empty: entries.length === 0 };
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

  const rows: { key: Panel; icon: typeof Medal; title: string; value: string }[] = [
    ...(recap ? [{ key: "week" as const, icon: CalendarDays, title: "Tu semana", value: recap.volumeKg > 0 ? `${groupedInt(recap.volumeKg)} kg` : `${recap.sessions} ${sessionsLabel(recap.sessions)}` }] : []),
    ...(topLevel ? [{ key: "levels" as const, icon: TrendingUp, title: "Niveles de fuerza", value: topLevel.level.name }] : []),
    { key: "achievements", icon: Medal, title: "Logros", value: `${unlocked.length} de ${ACHIEVEMENTS.length}` },
    ...(friends.code ? [{ key: "friends" as const, icon: Users, title: "Amigos", value: friends.friends.length ? String(friends.friends.length) : "Invitar" }] : []),
  ];

  return (
    <>
      <ListGroup className="mt-6 shrink-0" aria-label="Tu constancia en detalle">
        {rows.map(({ key, icon: Icon, title, value }) => (
          <ListRow key={key} leading={<Icon className="h-5 w-5 text-muted-foreground" strokeWidth={1.75} aria-hidden="true" />} title={title} value={value} chevron onClick={() => setPanel(key)} />
        ))}
      </ListGroup>
      <ResponsiveSheet open={panel !== null} onOpenChange={(open) => { if (!open) setPanel(null); }} title={rows.find((row) => row.key === shown)?.title ?? ""}>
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
          {shown === "achievements" && (
            <>
              <ul>
                {[...unlocked].reverse().map((item) => (
                  <li key={item.id} className="flex min-h-[56px] items-center gap-3">
                    <Medal className="h-5 w-5 shrink-0 text-primary" aria-hidden="true" />
                    <span className="min-w-0"><span className="block type-body font-semibold">{item.title}</span><span className="block type-footnote text-muted-foreground">{item.detail}</span></span>
                  </li>
                ))}
              </ul>
              {unlocked.length < ACHIEVEMENTS.length && (
                <p className="mt-2 type-footnote text-muted-foreground">{unlocked.length ? "Los demás son sorpresa." : "El primero llega con tu primer entreno."}</p>
              )}
            </>
          )}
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
