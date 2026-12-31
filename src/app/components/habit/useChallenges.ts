import { useCallback, useEffect, useState } from "react";
import { supabase } from "@/shared/integrations/supabase/client";
import type { Challenge } from "@/shared/lib/challenges";

interface Stored { items: Challenge[]; at: string }
const key = (userId: string) => `autopilot:challenges:${userId}`;
const readLocal = (userId: string): Stored => {
  try {
    const saved = JSON.parse(localStorage.getItem(key(userId)) ?? "null") as Stored | null;
    return saved && Array.isArray(saved.items) ? saved : { items: [], at: "" };
  } catch { return { items: [], at: "" }; }
};
/** La tabla llega con `20261231140000_user_challenges.sql`; los tipos generados aún no la conocen. */
interface Table {
  select: (columns: string) => { eq: (column: string, value: string) => { maybeSingle: () => PromiseLike<{ data: unknown; error: unknown }> } };
  upsert: (row: Record<string, unknown>) => PromiseLike<{ error: unknown }>;
}
const table = () => (supabase.from.bind(supabase) as unknown as (name: string) => Table)("user_challenges");

/** Tus retos: al momento en el navegador y, detrás, en tu cuenta; manda la copia más reciente (`ChallengeStore` en la app). */
export async function loadChallenges(userId: string): Promise<Challenge[]> {
  const local = readLocal(userId);
  try {
    const { data, error } = await table().select("items, updated_at").eq("user_id", userId).maybeSingle();
    const row = data as { items: Challenge[]; updated_at: string } | null;
    if (error || !row || !Array.isArray(row.items)) { if (!error && local.items.length) push(userId, local); return local.items; }
    if (local.at && Date.parse(local.at) > Date.parse(row.updated_at)) { push(userId, local); return local.items; }
    try { localStorage.setItem(key(userId), JSON.stringify({ items: row.items, at: row.updated_at })); } catch { /* sin espacio */ }
    return row.items;
  } catch { return local.items; }
}
function push(userId: string, stored: Stored) {
  void Promise.resolve(table().upsert({ user_id: userId, items: stored.items, updated_at: stored.at })).catch(() => undefined);
}
export function saveChallenges(userId: string, items: Challenge[]) {
  const stored = { items, at: new Date().toISOString() };
  try { localStorage.setItem(key(userId), JSON.stringify(stored)); } catch { /* sin espacio */ }
  push(userId, stored);
}

export function useChallenges(userId: string) {
  const [items, setItems] = useState<Challenge[]>(() => readLocal(userId).items);
  useEffect(() => { let active = true; void loadChallenges(userId).then((value) => { if (active) setItems(value); }); return () => { active = false; }; }, [userId]);
  const save = useCallback((next: Challenge[]) => { setItems(next); saveChallenges(userId, next); }, [userId]);
  return { items, save };
}
