import { useEffect, useState } from "react";
import { useNavigate, useParams } from "react-router-dom";
import { RoutinePhoto } from "@/app/components/session/SessionCover";
import { BrandMark } from "@/shared/components/ui/brand-mark";
import { Button } from "@/shared/components/ui/button";
import { Spinner } from "@/shared/components/ui/spinner";
import { useAuth } from "@/shared/contexts/AuthContext";
import { supabase } from "@/shared/integrations/supabase/client";
import { hapticTap } from "@/shared/lib/native";
import { fetchRoutineLink, ROUTINE_LINK_ANSWERS, savePendingRoutine, type LinkedRoutine } from "@/shared/lib/routineShares";

const db = supabase as unknown as Parameters<typeof fetchRoutineLink>[0];
const onIPhone = () => /iPhone|iPod/.test(navigator.userAgent);

/** El enlace de una rutina (`/rutina/…`): se ve entera y se abre en la app o en la web, donde espera en Entreno. */
export default function RoutineInvite() {
  const code = (useParams().code ?? "").replace(/[^a-z0-9]/gi, "").toUpperCase();
  const { user, loading } = useAuth();
  const navigate = useNavigate();
  const [routine, setRoutine] = useState<LinkedRoutine | "missing" | null | undefined>(undefined);
  const [attempt, setAttempt] = useState(0);
  useEffect(() => {
    let on = true;
    setRoutine(undefined);
    void fetchRoutineLink(db, code).then((value) => { if (on) setRoutine(value); });
    return () => { on = false; };
  }, [code, attempt]);

  const go = (path: string) => { void hapticTap(); savePendingRoutine(code); navigate(path); };

  if (routine === undefined || loading) return <main className="grid min-h-dvh place-items-center bg-background"><Spinner size="lg" /></main>;
  if (routine === null || routine === "missing") return (
    <main className="flex min-h-dvh flex-col items-center justify-center bg-background px-6 text-center">
      <BrandMark size={52} label="Autopilot" />
      <h1 className="mt-8 type-title1">{routine === null ? "No se pudo abrir la rutina" : ROUTINE_LINK_ANSWERS.missing}</h1>
      <p className="mt-3 max-w-[34ch] type-body text-muted-foreground">{routine === null ? "Revisa tu conexión y vuelve a intentarlo." : "Pídele que te lo mande otra vez."}</p>
      <Button size="lg" className="mt-8 w-full max-w-[340px]" onClick={() => { void hapticTap(); if (routine === null) setAttempt((n) => n + 1); else navigate(user ? "/dashboard" : "/"); }}>
        {routine === null ? "Reintentar" : "Ir a Autopilot"}
      </Button>
    </main>
  );

  return (
    <main className="flex min-h-dvh flex-col items-center bg-background px-5 py-8 pb-[max(2rem,env(safe-area-inset-bottom))]">
      <BrandMark size={40} label="Autopilot" />
      <div className="surface-card mt-6 w-full max-w-md overflow-hidden">
        <RoutinePhoto url={routine.cover_url} days={routine.days} className="h-[160px]" />
        <div className="p-5 pt-4">
          <h1 className="type-title1">{routine.name}</h1>
          <p className="mt-1 type-subhead text-muted-foreground">{`${routine.from_name ?? "Alguien"} te pasa esta rutina`}</p>
          <ul className="mt-4">
            {routine.days.map((day, i) => (
              <li key={`${day.day}-${i}`} className="py-3 [&+li]:sep-t">
                <p className="type-headline">{day.day_title || `Sesión ${i + 1}`}</p>
                <p className="mt-0.5 type-subhead text-muted-foreground">{(day.exercises ?? []).map((exercise) => exercise.name).join(", ")}</p>
              </li>
            ))}
          </ul>
        </div>
      </div>
      <div className="mt-6 flex w-full max-w-md flex-col gap-3">
        {onIPhone() && <Button asChild size="lg"><a href={`autopilot://rutina/${code}`} onClick={() => void hapticTap()}>Abrir en la app</a></Button>}
        {user ? <Button size="lg" variant={onIPhone() ? "secondary" : "default"} onClick={() => go("/dashboard?section=training")}>Verla en mis rutinas</Button> : (
          <>
            <Button size="lg" variant={onIPhone() ? "secondary" : "default"} onClick={() => go("/onboarding")}>Empezar gratis</Button>
            <Button size="lg" variant="secondary" onClick={() => go("/login")}>Ya tengo cuenta</Button>
          </>
        )}
      </div>
    </main>
  );
}
