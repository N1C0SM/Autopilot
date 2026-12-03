import type { DayPlan } from "@/shared/types/training";
import { ROUTINE_KEYS } from "@/shared/lib/routineOrder";

/**
 * Biblioteca de rutinas propias («Mis rutinas guardadas») y «Aplicar esta rutina».
 *
 * La biblioteca vive en `training_plan.routines_json`: una lista de sesiones (DayPlan) donde cada
 * rutina son las que comparten `routine_id`. No ocupa el plan: solo al aplicarla sus sesiones pasan a
 * `workouts_json` (con `custom: true`, que generate-plan nunca toca) y `active_routine_id` la marca
 * como «En tu plan». Es `CustomRoutines` + `TrainingRepo.applyRoutine` en la app nativa.
 */

export type LibraryRoutine = { id: string; name: string; sessions: DayPlan[] };

const clean = (text: string | null | undefined) => String(text ?? "").trim();
const clone = <T,>(value: T): T => JSON.parse(JSON.stringify(value)) as T;

export const LIBRARY_DEFAULT_NAME = "Mi rutina";

/** Clave de una rutina: su `routine_id` o, en datos antiguos, su nombre. */
export const libraryKey = (plan: Pick<DayPlan, "routine_id" | "routine_name">): string =>
  clean(plan.routine_id) || clean(plan.routine_name) || LIBRARY_DEFAULT_NAME;

/** Agrupa la lista guardada en rutinas, en el orden en que se crearon. */
export function groupLibrary(raw: unknown): LibraryRoutine[] {
  if (!Array.isArray(raw)) return [];
  const byId = new Map<string, LibraryRoutine>();
  for (const item of raw as DayPlan[]) {
    if (!item || typeof item !== "object" || typeof item.day !== "string") continue;
    const id = libraryKey(item);
    const group = byId.get(id) ?? { id, name: clean(item.routine_name) || LIBRARY_DEFAULT_NAME, sessions: [] };
    group.sessions.push(item);
    byId.set(id, group);
  }
  return [...byId.values()];
}

/** Lista plana para guardar (`routines_json`). */
export const flattenLibrary = (routines: readonly LibraryRoutine[]): DayPlan[] =>
  routines.flatMap((r) => r.sessions.map((s) => ({ ...clone(s), routine_id: r.id, routine_name: r.name, custom: true })));

/**
 * El plan que queda al aplicar una rutina: tu semana pasa a ser esa rutina. Cada sesión va en su
 * día; si dos caen el mismo (o el día no es válido), la segunda va al siguiente libre.
 */
export function routinePlan(routine: LibraryRoutine): DayPlan[] {
  const plans: DayPlan[] = [];
  for (const session of routine.sessions) {
    const copy = clone(session);
    if (!ROUTINE_KEYS.includes(copy.day) || plans.some((p) => p.day === copy.day)) {
      const free = ROUTINE_KEYS.find((key) => !plans.some((p) => p.day === key));
      if (!free) continue;
      copy.day = free;
    }
    plans.push({ ...copy, custom: true, routine_id: routine.id, routine_name: clean(copy.routine_name) || routine.name });
  }
  return plans;
}

/** «Guardar mi semana como rutina»: las sesiones de gimnasio del plan, como una rutina nueva. */
export function routineFromWeek(plans: readonly DayPlan[], name: string, id: string): LibraryRoutine | null {
  const sessions = plans
    .filter((p) => p.type === "gimnasio" && Array.isArray(p.exercises) && p.exercises.length > 0)
    .map((p) => ({ ...clone(p), day_title: clean(p.day_title) || clean(p.routine_name) || undefined }));
  if (sessions.length === 0) return null;
  const finalName = clean(name) || LIBRARY_DEFAULT_NAME;
  return { id, name: finalName, sessions: sessions.map((s) => ({ ...s, routine_id: id, routine_name: finalName, custom: true })) };
}

/** «3 sesiones · Lunes, Miércoles, Viernes». */
export function libraryMeta(routine: LibraryRoutine): string {
  const n = routine.sessions.length;
  const days = routine.sessions.map((s) => s.day).filter((d) => ROUTINE_KEYS.includes(d));
  return `${n} ${n === 1 ? "sesión" : "sesiones"}${days.length ? ` · ${days.join(", ")}` : ""}`;
}

type Client = {
  from: (table: "training_plan") => {
    select: (cols: string) => { eq: (c: string, v: string) => { maybeSingle: () => PromiseLike<{ data: Record<string, unknown> | null; error: unknown }> } };
    update: (row: Record<string, unknown>) => { eq: (c: string, v: string) => PromiseLike<{ error: unknown }> };
    upsert: (row: Record<string, unknown>, opts: { onConflict: string }) => PromiseLike<{ error: unknown }>;
  };
};

/** Lee la biblioteca. `available: false` si la base aún no tiene las columnas (migración pendiente). */
export async function fetchLibrary(client: Client, userId: string): Promise<{ available: boolean; routines: LibraryRoutine[]; activeId: string | null }> {
  const { data, error } = await client.from("training_plan").select("routines_json, active_routine_id").eq("user_id", userId).maybeSingle();
  if (error) return { available: false, routines: [], activeId: null };
  return { available: true, routines: groupLibrary(data?.routines_json), activeId: (data?.active_routine_id as string | null) ?? null };
}

/** Guarda la biblioteca entera (sin tocar el plan). */
export async function saveLibrary(client: Client, userId: string, routines: readonly LibraryRoutine[]): Promise<boolean> {
  const { error } = await client.from("training_plan").update({ routines_json: flattenLibrary(routines) }).eq("user_id", userId);
  return !error;
}

/** Aplica la rutina: el plan pasa a ser sus sesiones y queda marcada como activa. */
export async function applyLibraryRoutine(client: Client, userId: string, routine: LibraryRoutine): Promise<DayPlan[] | null> {
  const plans = routinePlan(routine);
  if (plans.length === 0) return null;
  const { error } = await client.from("training_plan").upsert(
    { user_id: userId, workouts_json: plans, updated_at: new Date().toISOString() },
    { onConflict: "user_id" },
  );
  if (error) return null;
  // La marca «En tu plan» es secundaria: si falla, el plan ya está aplicado.
  await client.from("training_plan").update({ active_routine_id: routine.id }).eq("user_id", userId);
  return plans;
}
