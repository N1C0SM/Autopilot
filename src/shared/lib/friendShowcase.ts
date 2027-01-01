import type { DayPlan } from "@/shared/types/training";
import { supabase } from "@/shared/integrations/supabase/client";
import { habitStats, strengthLevel, unlockedAchievements } from "@/shared/lib/habit";

/** Lo que un amigo enseña en su ficha: medallas y rutinas (`FriendShowcase` en la app; `20261231236000_friend_showcase.sql`). */
export interface FriendRoutine { key: string; name: string; cover_url: string | null; days: DayPlan[] }
/** `null` en lo que no enseña. */
export interface FriendShowcase { medals: string[] | null; routines: FriendRoutine[] | null }
export interface MyShowcase { medals_public: boolean; routines_public: boolean; /** «Ana ha entrenado Push» en tus grupos. */ workouts_public?: boolean }

const rpc = supabase.rpc.bind(supabase) as unknown as (fn: string, args?: Record<string, unknown>) => PromiseLike<{ data: unknown; error: unknown }>;

/** `null` si el servidor aún no tiene las funciones: no se enseña nada. */
export async function loadMyShowcase(): Promise<MyShowcase | null> {
  const { data, error } = await rpc("my_showcase");
  return error || !Array.isArray(data) ? null : (data[0] as MyShowcase | undefined) ?? null;
}
export const saveMyShowcase = async (value: MyShowcase) => !(await rpc("set_my_showcase", { p_medals: value.medals_public, p_routines: value.routines_public, ...(value.workouts_public !== undefined && { p_workouts: value.workouts_public }) })).error;
export const publishMedals = (ids: string[]) => { if (ids.length) void Promise.resolve(rpc("set_my_medals", { p_ids: ids })).catch(() => undefined); };
export async function loadFriendShowcase(friend: string): Promise<FriendShowcase | null> {
  const { data, error } = await rpc("get_friend_showcase", { p_friend: friend });
  return error || !data || typeof data !== "object" ? null : data as FriendShowcase;
}
export const CLAIM_ANSWERS = { added: "Te espera en Entreno para guardarla.", have: "Ya la tienes en Mis rutinas.", missing: "Ya no la enseña.", error: "No se pudo guardar. Inténtalo de nuevo." };
export async function claimFriendRoutine(friend: string, key: string): Promise<keyof typeof CLAIM_ANSWERS> {
  const { data, error } = await rpc("claim_friend_routine", { p_friend: friend, p_key: key });
  return !error && (data === "added" || data === "have" || data === "missing") ? data : "error";
}
/** Lo que no enseña, dicho en una línea; vacío si lo enseña todo. */
export function hiddenLine(name: string, show: FriendShowcase): string {
  const what = [show.medals ? "" : "sus medallas", show.routines ? "" : "sus rutinas"].filter(Boolean);
  return what.length ? `${name} no enseña ${what.join(" ni ")}.` : "";
}

/** Tus cifras y los logros que ya tienes, de tus series guardadas (`HabitProgress.build` en la app). */
export function historyAchievements(history: Record<string, { date: string; volumeKg: number; bestEstimated1RmKg: number | null }[]>) {
  const entries = Object.entries(history).flatMap(([exercise, list]) => list.map((e) => ({ exercise, day: e.date.slice(0, 10), volumeKg: e.volumeKg })));
  const levels = Object.values(history).flatMap((list) => {
    const marks = [...list].sort((a, b) => a.date.localeCompare(b.date)).flatMap((e) => (e.bestEstimated1RmKg === null ? [] : [e.bestEstimated1RmKg]));
    const level = marks.length > 1 ? strengthLevel(marks[0], Math.max(...marks)) : null;
    return level ? [level.index] : [];
  });
  const stats = habitStats(entries, Math.max(-1, ...levels));
  return { stats, unlocked: unlockedAchievements(stats), empty: entries.length === 0 };
}
