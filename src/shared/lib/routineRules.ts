import { useEffect, useState } from "react";
import { supabase } from "@/shared/integrations/supabase/client";
import { routineLimits, type RoutineLimits } from "@/shared/lib/publishRules";

type Row = Record<string, unknown>;
type Rpc = (fn: string) => PromiseLike<{ data: Row | null; error: unknown }>;

/** Las reglas de Admin → Reglas. `live` = las sirve la base: solo entonces se esconde en Comunidad lo que no las cumple. */
export async function fetchRoutineLimits(): Promise<{ limits: RoutineLimits; live: boolean }> {
  const { data, error } = await (supabase.rpc.bind(supabase) as unknown as Rpc)("get_routine_rules");
  if (!error && data) return { limits: routineLimits(data), live: true };
  // Sin la función todavía: el admin puede leer la tabla; los demás, los valores de partida del motor.
  const { data: row } = await supabase.from("training_rules").select("*").limit(1).maybeSingle();
  return { limits: routineLimits((row as Row | null) ?? {}), live: false };
}

export function useRoutineLimits(): RoutineLimits {
  const [limits, setLimits] = useState(routineLimits);
  useEffect(() => { let on = true; void fetchRoutineLimits().then((next) => { if (on) setLimits(next.limits); }, () => undefined); return () => { on = false; }; }, []);
  return limits;
}
