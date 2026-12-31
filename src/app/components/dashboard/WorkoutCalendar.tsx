import { useEffect, useMemo, useState } from "react";
import { ChevronRight } from "lucide-react";
import { HueTile } from "@/app/components/session/SessionCover";
import { ExerciseThumb } from "@/app/components/ExerciseMedia";
import { StreakCalendar } from "@/app/components/habit/StreakSummary";
import ResponsiveSheet from "@/app/components/dashboard/ResponsiveSheet";
import { useExerciseImages } from "@/shared/hooks/useExerciseImages";
import { supabase } from "@/shared/integrations/supabase/client";
import { addDays, habitStreak, toYmd } from "@/shared/lib/habit";
import { buildRecentSessions, sessionDay, type SessionLogRow } from "@/shared/lib/recentSessions";
import { hapticSelection } from "@/shared/lib/native";
import { readScreen, writeScreen } from "@/shared/lib/screenCache";
import { groupedInt } from "@/shared/lib/workoutSummaryFormat";

const CACHE = "workout-calendar";
interface Done { day_label: string; completed_at: string }
interface Data { logs: SessionLogRow[]; done: Done[] }

/** Todos tus entrenos en un calendario, en la hoja de la racha: al tocar un día, una línea dice qué hiciste; al entrar en ella, todo el detalle (`WorkoutCalendar` en la app). */
export default function WorkoutCalendar({ userId, plans, known, refreshKey }: {
  userId: string;
  /** Sesiones de la rutina: su clave, su nombre y sus ejercicios. */
  plans: { day: string; name: string; exercises: string[] }[];
  /** Días que ya cuenta la racha: el mismo número en la cifra y en el calendario. */
  known: ReadonlySet<string>;
  /** Cambia al terminar un entreno: vuelve a leer. */
  refreshKey: string;
}) {
  const [{ logs, done }, setData] = useState<Data>(() => readScreen<Data>(userId, CACHE) ?? { logs: [], done: [] });
  const [shown, setShown] = useState<string | null>(null);
  const [open, setOpen] = useState(false);

  useEffect(() => {
    let active = true;
    const since = toYmd(addDays(-370, new Date()));
    void Promise.all([
      supabase.from("workout_logs").select("exercise_name, day_label, logged_at, sets_completed")
        .eq("user_id", userId).gte("logged_at", since).order("logged_at", { ascending: false }).order("created_at", { ascending: true }).limit(1000),
      supabase.from("day_completions").select("day_label, completed_at")
        .eq("user_id", userId).gte("completed_at", since).order("completed_at", { ascending: false }).limit(1000),
    ]).then(([a, b]) => {
      if (!active || a.error || b.error || !a.data || !b.data) return;
      const next = { logs: a.data as SessionLogRow[], done: b.data as Done[] };
      setData(next);
      writeScreen(userId, CACHE, next);
    });
    return () => { active = false; };
  }, [userId, refreshKey]);

  const sessions = useMemo(() => buildRecentSessions(logs, plans, Infinity), [logs, plans]);
  const days = useMemo(() => new Set([...known, ...sessions.map((s) => s.date), ...done.map((d) => String(d.completed_at).slice(0, 10))]), [known, sessions, done]);
  const frozen = useMemo(() => habitStreak(days).frozen, [days]);
  const list = sessions.filter((s) => s.date === shown);
  const images = useExerciseImages([...new Set(list.flatMap((s) => s.exercises.map((e) => e.name)))]);
  // Hecho sin series apuntadas (una actividad, un entreno marcado a mano): al menos, su nombre.
  const bare = list.length ? [] : [...new Set(done.filter((d) => String(d.completed_at).slice(0, 10) === shown)
    .map((d) => plans.find((p) => p.day === d.day_label)?.name ?? "Entreno"))];
  if (!list.length && !bare.length) bare.push("Entreno");

  return (
    <section aria-label="Calendario de entrenos">
      <StreakCalendar days={days} frozen={frozen} selected={shown} onSelect={(day) => setShown((now) => (now === day ? null : day))} />
      {shown && (
        <div key={shown} aria-live="polite" className="mt-4 border-t border-foreground/10 pt-2 animate-in fade-in-0 duration-200 motion-reduce:animate-none">
          {list.map((session) => (
            <button key={session.key} type="button" onClick={() => { void hapticSelection(); setOpen(true); }} aria-label={`${sessionDay(shown)}: ${session.title}. Ver el detalle`}
              className="flex min-h-14 w-full items-center gap-3 py-2 text-left transition-opacity active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
              <HueTile exercises={session.exercises.map((exercise) => exercise.name)} size={48} />
              <span className="min-w-0 flex-1"><span className="block truncate type-headline">{session.title}</span><span className="block type-footnote text-muted-foreground">{sessionDay(shown)}</span></span>
              <ChevronRight className="h-4 w-4 shrink-0 text-muted-foreground/60" strokeWidth={2.5} aria-hidden="true" />
            </button>
          ))}
          {bare.map((name) => <p key={name} className="py-3"><span className="block type-headline">{name}</span><span className="block type-footnote text-muted-foreground">{sessionDay(shown)}</span></p>)}
        </div>
      )}
      <ResponsiveSheet open={open} onOpenChange={setOpen} title={shown ? sessionDay(shown) : ""}>
        <div className="flex min-h-0 flex-col gap-3 overflow-y-auto pb-6 pt-2">
          {list.map((session) => (
            <article key={session.key} className="surface-card shrink-0 p-4">
              <h3 className="type-title3">{session.title}</h3>
              <dl className="mt-3 flex gap-8">
                {session.volumeKg > 0 && <Stat title="Volumen" value={`${groupedInt(session.volumeKg)} kg`} />}
                <Stat title="Series" value={String(session.sets)} />
                <Stat title="Ejercicios" value={String(session.exercises.length)} />
              </dl>
              <ul className="mt-4 space-y-3">
                {session.exercises.map((exercise, i) => (
                  <li key={`${exercise.name}-${i}`} className="flex items-center gap-3">
                    <ExerciseThumb image={images[exercise.name]} name={exercise.name} size="sm" />
                    <span className="min-w-0 flex-1 type-subhead">{exercise.sets} × {exercise.name}</span>
                    <span className="shrink-0 type-subhead tabular-nums text-muted-foreground">{exercise.best}</span>
                  </li>
                ))}
              </ul>
            </article>
          ))}
        </div>
      </ResponsiveSheet>
    </section>
  );
}

const Stat = ({ title, value }: { title: string; value: string }) => (
  <div><dt className="type-caption1 text-muted-foreground">{title}</dt><dd className="type-subhead font-semibold tabular-nums">{value}</dd></div>
);
