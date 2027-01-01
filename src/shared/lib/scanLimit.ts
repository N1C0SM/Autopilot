import { useCallback, useEffect, useState } from "react";
import { supabase } from "@/shared/integrations/supabase/client";

/** Free: un escáner cada cuatro semanas; lo decide el servidor (`scan-limit.ts`; `FreeScan` en la app, mismos textos). */
export const scanLimitTitle = (next: Date) => `Tu próximo escáner, el ${next.toLocaleDateString("es-ES", { day: "numeric", month: "long" })}`;
export const SCAN_LIMIT = {
  detail: "Gratis tienes uno cada 4 semanas, lo que tarda en notarse un cambio. Con Plus, cuando quieras.",
  button: "Ver Autopilot Plus",
  code: "scan_limit",
} as const;

const key = (userId: string) => `free-scan-next|${userId}`;
const future = (value: string | null | undefined) => { const date = value ? new Date(value) : null; return date && date.getTime() > Date.now() ? date : null; };

/** Cuándo toca el siguiente; `null`, ya se puede. Lo último que dijo el servidor sale al instante. */
export function useFreeScan(userId: string | undefined) {
  const [next, setNext] = useState<Date | null>(() => { try { return userId ? future(localStorage.getItem(key(userId))) : null; } catch { return null; } });
  const refresh = useCallback(async () => {
    if (!userId) return;
    const { data, error } = await supabase.functions.invoke("analyze-physique", { body: { check: true } });
    if (error || !data || !("next_at" in data)) return;
    const value = data.next_at as string | null;
    setNext(future(value));
    try { if (value) localStorage.setItem(key(userId), value); else localStorage.removeItem(key(userId)); } catch { /* Sin almacenamiento, se pregunta cada vez. */ }
  }, [userId]);
  useEffect(() => { void refresh(); }, [refresh]);
  return { next, refresh };
}
