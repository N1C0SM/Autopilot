import { useEffect, useRef, useState } from "react";
import { Share } from "lucide-react";
import { toast } from "sonner";
import { AddFriendCard, useFriends } from "@/app/components/habit/Friends";
import { RoutinePhoto } from "@/app/components/session/SessionCover";
import { Button } from "@/shared/components/ui/button";
import { supabase } from "@/shared/integrations/supabase/client";
import { loadGroups } from "@/shared/lib/friendGroups";
import { toYmd } from "@/shared/lib/habit";
import { myRoutines } from "@/shared/lib/myRoutines";
import { hapticNotify, hapticTap } from "@/shared/lib/native";
import { createRoutineLink, routineLinkText } from "@/shared/lib/routineShares";
import { inviteText, TOGETHER_COPY, togetherLine } from "@/shared/lib/trainTogether";
import type { DayPlan } from "@/shared/types/training";

export interface Together { name: string; text: string; days: DayPlan[] }
const seenKey = (userId: string) => `autopilot_train_together_${userId}`;
const wasSeen = (userId: string) => { try { return localStorage.getItem(seenKey(userId)) !== null; } catch { return true; } };

/** Con un entreno recién acabado, sin amigos ni grupos y una sola vez: lo que se manda. Se prepara mientras miras tus tarjetas; si no llega a tiempo, otro día. */
export function useTrainTogether(active: boolean, userId: string | undefined, day: DayPlan | null | undefined): Together | null {
  const [ready, setReady] = useState<Together | null>(null);
  // El plan se recalcula en cada pintado: manda su clave, no el objeto.
  const plan = useRef(day);
  plan.current = day;
  const key = day?.day;
  useEffect(() => {
    const day = plan.current;
    if (!active || !userId || !key || !day?.exercises?.length || wasSeen(userId)) { setReady(null); return; }
    let on = true;
    const rpc = supabase.rpc?.bind(supabase) as unknown as ((fn: string, args?: Record<string, unknown>) => PromiseLike<{ data: unknown; error: unknown }>) | undefined;
    if (!rpc) return;
    void (async () => {
      const [name, friends, groups] = await Promise.all([rpc("my_username"), rpc("get_friends", { p_today: toYmd(new Date()) }), loadGroups()]);
      if (typeof name.data !== "string" || friends.error || !Array.isArray(friends.data) || friends.data.length || !groups || groups.length) return;
      // La rutina entera de la que sale; un entreno suelto va tal cual.
      const routine = (await myRoutines(userId)).find((item) => item.sessions.some((session) => session.day === day.day))
        ?? { id: "", name: day.day_title?.trim() || day.routine_name?.trim() || "Mi rutina", sessions: [day] };
      const code = await createRoutineLink(supabase as unknown as Parameters<typeof createRoutineLink>[0], routine);
      if (on && code) setReady({ name: routine.name, text: inviteText(routineLinkText(routine.name, code), name.data), days: routine.sessions });
    })().catch(() => undefined);
    return () => { on = false; };
  }, [active, userId, key]);
  return ready;
}

/** Tras tu primer entreno, al tocar «Listo»: con quién entrenas (`TrainTogether` en la app). */
export default function TrainTogether({ userId, invite, onDone }: { userId: string; invite: Together; onDone: () => void }) {
  const social = useFriends();
  const [sent, setSent] = useState(false);
  useEffect(() => { try { localStorage.setItem(seenKey(userId), "1"); } catch { /* sin espacio */ } }, [userId]);
  const send = async () => {
    void hapticTap();
    try {
      if (navigator.share) await navigator.share({ text: invite.text });
      else { await navigator.clipboard.writeText(invite.text); toast.success("Enlace copiado"); }
      void hapticNotify("success");
      setSent(true);
    } catch (error) {
      if ((error as Error)?.name !== "AbortError") toast.error("No se pudo compartir. Inténtalo de nuevo.");
    }
  };
  return (
    <section aria-label={TOGETHER_COPY.title} className="flex min-h-0 flex-col gap-5 overflow-y-auto px-5 pb-3 pt-6 animate-in fade-in">
      <div>
        <h2 className="type-title1">{TOGETHER_COPY.title}</h2>
        <p className="mt-2 type-body text-muted-foreground">{togetherLine(invite.name)}</p>
      </div>
      {/* Lo que mandas, a la vista. */}
      <RoutinePhoto url={invite.days.find((d) => d.cover_url)?.cover_url} days={invite.days} className="h-44 shrink-0 rounded-[20px]" />
      <Button type="button" variant="hero" size="lg" className="w-full" onClick={() => void send()}><Share aria-hidden="true" />{TOGETHER_COPY.send}</Button>
      {social.username && <AddFriendCard social={social} title={TOGETHER_COPY.known} />}
      <Button type="button" variant="plain" size="lg" className="w-full" onClick={() => { void hapticTap(); onDone(); }}>{sent || social.friends.length ? TOGETHER_COPY.done : TOGETHER_COPY.later}</Button>
    </section>
  );
}
