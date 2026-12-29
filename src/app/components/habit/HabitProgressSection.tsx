import { useEffect, useMemo, useState } from "react";
import { CalendarDays, Dumbbell, Award, PersonStanding, Plus, Share, TrendingUp, Users } from "lucide-react";
import { toast } from "sonner";
import { Button } from "@/shared/components/ui/button";
import { hapticNotify, hapticSelection, shareFileOrImage } from "@/shared/lib/native";
import {
  ACHIEVEMENTS, achievementValue, addDays, longestStreak, strengthLevel, unlockedAchievements, weeklyRecap,
  toYmd, type HabitEntry, type StrengthLevel, type WeeklyRecap,
} from "@/shared/lib/habit";
import { muscleLoads, musclesForExercise, type MuscleLoad } from "@/shared/lib/muscleMapping";
import { BRAND_PHOTOS } from "@/shared/lib/brandPhotos";
import { createStoryCanvas, drawBackdrop, drawPhoto, drawStoryText, exportStory, loadStoryFonts, loadStoryImage, STORY_INK } from "@/shared/lib/storyCanvas";
import type { ExerciseHistoryEntry, TrainingOverview } from "@/shared/lib/workoutMetrics";
import { groupedInt, kgText } from "@/shared/lib/workoutSummaryFormat";
import { AchievementsGrid, Medal, MEDAL_GOLD } from "@/app/components/habit/AchievementsGrid";
import { ProgressCircles, ProgressPanel, WeekBars } from "@/app/components/progress/ProgressPanel";
import { cn } from "@/shared/lib/utils";
import { FriendsPanel, RankingRows, useFriends } from "@/app/components/habit/Friends";
import { MuscleMapFigure } from "@/app/components/dashboard/MuscleMapFigure";
import ResponsiveSheet from "@/app/components/dashboard/ResponsiveSheet";

type Panel = "week" | "muscles" | "levels" | "achievements" | "friends";
const TITLES: Record<Panel, string> = { week: "Tu semana", muscles: "Músculos", levels: "Niveles de fuerza", achievements: "Logros", friends: "Amigos" };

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
  const [photo] = await Promise.all([loadStoryImage(BRAND_PHOTOS.gym), loadStoryFonts()]);
  const { canvas, ctx } = createStoryCanvas();
  const ink = STORY_INK.dark;
  const hasKg = recap.volumeKg > 0;
  const sessions = recap.sessions === 1 ? "Entreno" : "Entrenos";
  drawBackdrop(ctx, ink);
  if (photo) drawPhoto(ctx, photo, ink);
  drawStoryText(ctx, {
    eyebrow: weekTitle(recap.monday), title: "Mi semana", subtitle: topMuscles(recap.exercises) || "Resumen semanal",
    label: hasKg ? "Volumen total" : sessions, value: groupedInt(hasKg ? recap.volumeKg : recap.sessions), unit: hasKg ? "kg" : "",
    highlight: gain > 0 ? `+${groupedInt(gain)} kg más que la anterior` : null,
    stats: [
      [String(recap.sessions), sessions],
      ...(recap.records.length ? [[String(recap.records.length), recap.records.length === 1 ? "Récord" : "Récords"] as [string, string]] : []),
    ],
  }, ink);
  await shareFileOrImage({ blob: await exportStory(canvas), filename: "autopilot-semana.png", title: "Mi semana en Autopilot" });
}

/** Los datos de Progreso cada uno en su tarjeta, empezando por los logros; el detalle, en su hoja (como `HabitProgressSection` en la app). */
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
  const muscles = recap ? topMuscles(recap.exercises) : "";

  const loads = useMemo(() => muscleLoads(history, toYmd(addDays(-29, new Date()))), [history]);
  const current = weeks[weeks.length - 1];
  const thisWeek = current?.sessions ?? 0;
  // Kilos si los hay; con peso corporal, los entrenos.
  const byKg = weeks.some((w) => w.volumeKg > 0);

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
      <ProgressPanel title="Logros" icon={Award} detail={`${unlocked.length} de ${ACHIEVEMENTS.length}`} onClick={() => setPanel("achievements")}>
        <ProgressCircles items={highlights.map(({ item, progress }) => ({ id: item.id, circle: <Medal item={item} progress={progress} small />, text: item.title, on: progress >= 1 }))} />
      </ProgressPanel>
      {weeks.some((w) => w.sessions > 0) && (
        <ProgressPanel title="Esta semana" icon={CalendarDays} onClick={() => setPanel("week")}>
          <span className="flex items-baseline gap-1.5">
            <span className="type-figure text-[34px] leading-none tabular-nums">{groupedInt(byKg ? current?.volumeKg ?? 0 : thisWeek)}</span>
            <span className="type-title3 text-muted-foreground">{byKg ? "kg" : sessionsLabel(thisWeek)}</span>
          </span>
          {byKg && <span className="mt-1 block type-subhead tabular-nums text-muted-foreground">{thisWeek} {sessionsLabel(thisWeek)}</span>}
          <WeekBars values={weeks.slice(-8).map((w) => (byKg ? w.volumeKg : w.sessions))} />
        </ProgressPanel>
      )}
      {loads.length > 0 && (
        <ProgressPanel title="Músculos" icon={PersonStanding} detail="30 días" onClick={() => setPanel("muscles")}>
          <span className="flex items-center gap-5">
            <span aria-hidden="true" className="flex h-[150px] shrink-0 gap-1 [&_svg]:h-full [&_svg]:w-auto">
              {(["front", "back"] as const).map((side) => (
                <MuscleMapFigure key={side} side={side} muscles={loads.map((l) => l.id)}
                  intensityFor={(m) => `hsl(47 100% 74% / ${(loads.find((l) => l.id === m)?.share ?? 0) >= 0.5 ? 1 : 0.45})`} />
              ))}
            </span>
            <MuscleBars loads={loads.slice(0, 4)} />
          </span>
        </ProgressPanel>
      )}
      {levels.length > 0 && (
        <ProgressPanel title="Niveles de fuerza" icon={TrendingUp} onClick={() => setPanel("levels")}>
          <ProgressCircles items={levels.map((item) => ({
            id: item.name, text: item.name, detail: item.level.name,
            circle: (
              <span aria-hidden="true" className="relative flex h-[54px] w-[54px] items-center justify-center rounded-full bg-secondary text-foreground">
                <svg viewBox="0 0 64 64" className="absolute inset-0 -rotate-90"><circle cx="32" cy="32" r="30.5" fill="none" strokeWidth="3" strokeLinecap="round" pathLength={1} strokeDasharray={`${Math.max(0.02, item.level.progress)} 1`} className="stroke-primary" /></svg>
                <Dumbbell className="h-5 w-5" strokeWidth={2.25} />
              </span>
            ),
          }))} />
        </ProgressPanel>
      )}
      {friends.code && (
        <ProgressPanel title="Amigos" icon={Users} detail={friends.ranking.length > 1 ? "Esta semana" : undefined} onClick={() => setPanel("friends")}>
          {friends.ranking.length > 1 ? <RankingRows ranking={friends.ranking} limit={3} /> : <ProgressCircles items={[
            ...friends.friends.slice(0, 3).map((friend) => ({
              id: friend.friend_id, text: friend.name, on: friend.trained_this_week,
              // Dorado si ha entrenado esta semana, como el día en el calendario.
              circle: <span aria-hidden="true" className={cn("flex h-[54px] w-[54px] items-center justify-center rounded-full type-figure text-[26px]", friend.trained_this_week ? MEDAL_GOLD : "bg-secondary text-muted-foreground")}>{friend.name.slice(0, 1).toUpperCase()}</span>,
            })),
            { id: "invitar", text: "Invitar", circle: <span aria-hidden="true" className="flex h-[54px] w-[54px] items-center justify-center rounded-full border-[1.5px] border-dashed border-muted-foreground/50 text-primary"><Plus className="h-6 w-6" strokeWidth={2.5} /></span> },
          ]} />}
        </ProgressPanel>
      )}
      <ResponsiveSheet open={panel !== null} onOpenChange={(open) => { if (!open) setPanel(null); }} title={shown ? TITLES[shown] : ""}>
        <div className="min-h-0 overflow-y-auto pb-6">
          {shown === "week" && !recap && (
            <p className="type-body text-muted-foreground">Registra las series de un entreno y aquí verás tu semana.</p>
          )}
          {shown === "week" && recap && (
            <>
              <p className="type-footnote text-muted-foreground">{weekTitle(recap.monday)}</p>
              <p className="mt-3 flex items-baseline gap-1.5">
                <span className="type-figure text-[41px] leading-none">{groupedInt(recap.volumeKg > 0 ? recap.volumeKg : recap.sessions)}</span>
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
          {shown === "muscles" && <MuscleBars loads={loads} />}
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

/** Músculos con su barra, de más a menos trabajado. */
const MuscleBars = ({ loads }: { loads: MuscleLoad[] }) => (
  <span className="flex min-w-0 flex-1 flex-col gap-3.5">
    {loads.map(({ id, share }) => (
      <span key={id} className="block">
        <span className="block truncate type-subhead text-foreground">{id}</span>
        <span aria-hidden="true" className="mt-1.5 block h-[5px] overflow-hidden rounded-full bg-secondary">
          <span className={cn("block h-full rounded-full bg-primary", share < 0.5 && "opacity-55")} style={{ width: `${Math.round(share * 100)}%` }} />
        </span>
      </span>
    ))}
  </span>
);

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
