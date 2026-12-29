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
import { ListGroup, ListRow } from "@/shared/components/ui/list";
import { ProgressCircles, ProgressPanel, WeekBars } from "@/app/components/progress/ProgressPanel";
import { cn } from "@/shared/lib/utils";
import MuscleRanks from "@/app/components/habit/MuscleRanks";
import { muscleRanks } from "@/shared/lib/muscleRanks";
import { FriendsPanel, publishRanks, useFriends } from "@/app/components/habit/Friends";
import { MuscleMapFigure } from "@/app/components/dashboard/MuscleMapFigure";
import ResponsiveSheet from "@/app/components/dashboard/ResponsiveSheet";

type Panel = "week" | "muscles" | "achievements" | "friends";
const TITLES: Record<Panel, string> = { week: "Tu semana", muscles: "Músculos", achievements: "Logros", friends: "Amigos" };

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

/** Lo demás de Progreso, en una sola lista: una fila por dato y su detalle en una hoja (como `HabitProgressSection` en la app). */
export function HabitProgressSection({ userId, history, weekRequest = 0 }: {  /** La tarjeta de volumen, arriba, abre «Tu semana». */ weekRequest?: number; userId: string; history: Record<string, ExerciseHistoryEntry[]> }) {
  const [sharing, setSharing] = useState(false);
  const [panel, setPanel] = useState<Panel | null>(null);
  // Al cerrar, la hoja conserva su contenido mientras se va.
  const [shown, setShown] = useState<Panel | null>(null);
  useEffect(() => { if (panel) setShown(panel); }, [panel]);
  useEffect(() => { if (weekRequest) setPanel("week"); }, [weekRequest]);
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
  const ranks = useMemo(() => muscleRanks(history), [history]);
  const { code } = friends;
  useEffect(() => { if (code && Object.keys(ranks).length) publishRanks(ranks); }, [code, ranks]);
  const rows: { title: string; value?: string; open: () => void }[] = [
    { title: "Logros", value: `${unlocked.length} de ${ACHIEVEMENTS.length}`, open: () => setPanel("achievements") },
    ...(friends.code ? [{ title: "Amigos", value: friends.friends.length ? String(friends.friends.length) : "Invitar", open: () => setPanel("friends") }] : []),
  ];

  return (
    <>
      {/* El cuerpo con lo trabajado este mes: de un vistazo, qué llevas y qué falta. */}
      {loads.length > 0 && (
        <div className="mb-3">
          <ProgressPanel title="Músculos" detail="30 días" onClick={() => setPanel("muscles")}>
            <span className="flex items-center gap-5">
              <BodyPair loads={loads} className="h-[156px] shrink-0" />
              <MuscleBars loads={loads.slice(0, 4)} />
            </span>
          </ProgressPanel>
        </div>
      )}
      <ListGroup aria-label="Más de tu progreso">
        {rows.map((row) => <ListRow key={row.title} title={row.title} value={row.value} chevron onClick={row.open} />)}
      </ListGroup>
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
          {shown === "muscles" && <MuscleRanks ranks={ranks} social={friends} />}
          {shown === "achievements" && <AchievementsGrid stats={stats} />}
          {shown === "friends" && <FriendsPanel {...friends} />}
        </div>
      </ResponsiveSheet>
    </>
  );
}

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
