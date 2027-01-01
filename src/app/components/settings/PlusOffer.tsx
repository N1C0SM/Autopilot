import { useEffect, useState, type ReactNode } from "react";
import { supabase } from "@/shared/integrations/supabase/client";
import PlusPerkList from "@/app/components/dashboard/PlusPerkList";
import { euro } from "@/shared/lib/planCatalogCore";
import { firstCharge, type PlusFacts } from "@/shared/lib/plusPerks";

type Logged = { weight?: string | number; reps?: number; done?: boolean; isWarmup?: boolean };

/** La oferta de Plus en Ajustes, contada con lo tuyo: tus calorías, tu nota, tu última serie y tus amigos (`PlusView` en la app). */
export default function PlusOffer({ userId, name, price, kcal, friends, children }: {
  userId?: string; name: string; price: number; kcal?: number | null; friends: string[]; children: ReactNode;
}) {
  const [facts, setFacts] = useState<Pick<PlusFacts, "last" | "score">>({});
  useEffect(() => {
    if (!userId) return;
    let active = true;
    void Promise.all([
      supabase.from("scan_history").select("physique").eq("user_id", userId).not("physique", "is", null).order("taken_at", { ascending: false }).limit(1),
      supabase.from("workout_logs").select("exercise_name, sets_completed").eq("user_id", userId).order("logged_at", { ascending: false }).limit(20),
    ]).then(([scan, logs]) => {
      if (!active) return;
      const last = (logs.data ?? []).flatMap((row) => {
        const set = ((Array.isArray(row.sets_completed) ? row.sets_completed : []) as Logged[])
          .filter((item) => item.done && !item.isWarmup && Number(String(item.weight ?? "").replace(",", ".")) > 0 && Number(item.reps) > 0).pop();
        return set ? [{ name: row.exercise_name, weight: String(set.weight).replace(".", ","), reps: Number(set.reps) }] : [];
      })[0] ?? null;
      setFacts({ last, score: scan.data?.[0]?.physique != null ? Number(scan.data[0].physique) : null });
    }, () => undefined);
    return () => { active = false; };
  }, [userId]);
  return (
    <section aria-label={`Plan ${name}`} className="surface-card space-y-4 p-5">
      <div>
        <h3 className="type-title1">Plan {name}</h3>
        <p className="mt-0.5 type-subhead text-muted-foreground">Todo lo de Free y, además:</p>
      </div>
      <PlusPerkList plain facts={{ ...facts, kcal, friends }} />
      {children}
      <p className="text-center type-footnote text-muted-foreground">Hoy no pagas nada. El {firstCharge()}, {euro(price)} al mes si sigues. Cancelas cuando quieras.</p>
    </section>
  );
}
