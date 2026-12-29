import { useEffect, useState } from "react";
import { ExerciseThumb } from "@/app/components/ExerciseMedia";
import { supabase } from "@/shared/integrations/supabase/client";
import { hapticTap } from "@/shared/lib/native";
import { buildRecentSessions, sessionDay, type SessionLogRow } from "@/shared/lib/recentSessions";
import { readScreen, writeScreen } from "@/shared/lib/screenCache";
import { groupedInt } from "@/shared/lib/workoutSummaryFormat";

const CACHE = "home-recent";
const SHOWN = 3;

/** Tus últimos entrenos, como el inicio de Hevy: qué hiciste, cuánto y tu mejor serie de cada ejercicio (`RecentWorkouts` en la app). Sin entrenos no se muestra. */
export default function RecentWorkouts({ userId, plans, images, refreshKey }: {
  userId: string;
  plans: { name: string; exercises: string[] }[];
  images: Record<string, string | null | undefined>;
  /** Cambia al terminar un entreno: vuelve a leer. */
  refreshKey: string;
}) {
  const [rows, setRows] = useState<SessionLogRow[]>(() => readScreen<SessionLogRow[]>(userId, CACHE) ?? []);
  const [open, setOpen] = useState<string | null>(null);
  useEffect(() => {
    let active = true;
    void supabase.from("workout_logs").select("exercise_name, day_label, logged_at, sets_completed")
      .eq("user_id", userId).order("logged_at", { ascending: false }).order("created_at", { ascending: true }).limit(60)
      .then(({ data, error }) => {
        if (!active || error || !data) return;
        setRows(data as SessionLogRow[]);
        writeScreen(userId, CACHE, data);
      });
    return () => { active = false; };
  }, [userId, refreshKey]);

  const sessions = buildRecentSessions(rows, plans);
  if (!sessions.length) return null;
  return (
    <section aria-labelledby="ultimos-entrenos" className="space-y-3 pt-2 lg:col-span-2">
      <h2 id="ultimos-entrenos" className="type-title3">Últimos entrenos</h2>
      {sessions.map((session) => {
        const all = open === session.key, hidden = session.exercises.length - SHOWN;
        return (
          <article key={session.key} className="surface-card p-4">
            <div className="flex items-baseline justify-between gap-3">
              <h3 className="min-w-0 truncate type-headline">{session.title}</h3>
              <span className="shrink-0 type-footnote text-muted-foreground">{sessionDay(session.date)}</span>
            </div>
            <dl className="mt-2 flex gap-8">
              {session.volumeKg > 0 && <div><dt className="type-caption1 text-muted-foreground">Volumen</dt><dd className="type-subhead font-semibold tabular-nums">{groupedInt(session.volumeKg)} kg</dd></div>}
              <div><dt className="type-caption1 text-muted-foreground">Series</dt><dd className="type-subhead font-semibold tabular-nums">{session.sets}</dd></div>
              <div><dt className="type-caption1 text-muted-foreground">Ejercicios</dt><dd className="type-subhead font-semibold tabular-nums">{session.exercises.length}</dd></div>
            </dl>
            <ul className="mt-3 space-y-2.5">
              {(all ? session.exercises : session.exercises.slice(0, SHOWN)).map((exercise) => (
                <li key={exercise.name} className="flex items-center gap-3">
                  <ExerciseThumb image={images[exercise.name]} name={exercise.name} size="sm" />
                  <span className="min-w-0 flex-1 truncate type-subhead">{exercise.sets} × {exercise.name}</span>
                  <span className="shrink-0 type-subhead tabular-nums text-muted-foreground">{exercise.best}</span>
                </li>
              ))}
            </ul>
            {hidden > 0 && (
              <button type="button" aria-expanded={all} onClick={() => { void hapticTap(); setOpen(all ? null : session.key); }}
                className="-mb-2 mt-1 flex min-h-11 w-full items-center justify-center type-footnote font-semibold text-muted-foreground transition-opacity active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
                {all ? "Ver menos" : `Ver ${hidden} más`}
              </button>
            )}
          </article>
        );
      })}
    </section>
  );
}
