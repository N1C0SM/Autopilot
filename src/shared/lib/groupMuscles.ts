import { supabase } from "@/shared/integrations/supabase/client";
import type { MuscleRanks } from "@/shared/lib/muscleRanks";

/** Los músculos de todo un grupo, uno a uno (`GroupMuscle` en la app; `20261231233000_group_muscle_levels.sql`). */
export interface MusclePerson { user_id: string; name: string; is_me: boolean }
export interface GroupMuscle<P extends MusclePerson = MusclePerson> {
  name: string;
  /** Quien lo entrena, de más a menos nivel; a igualdad, tú primero. */
  rows: { person: P; level: number; place: number }[];
  leaders: P[];
  text: string;
  mine: boolean;
}

/** Cada músculo que entrena alguien: primero los que más compartís. Lo que uno no entrena no es perder. */
export function groupMuscles<P extends MusclePerson>(people: P[], levels: Record<string, MuscleRanks>): GroupMuscle<P>[] {
  const names = [...new Set(people.flatMap((p) => Object.keys(levels[p.user_id] ?? {})))];
  return names.map((name) => {
    const found = people.flatMap((person) => { const level = levels[person.user_id]?.[name]; return level === undefined ? [] : [{ person, level }]; })
      .sort((a, b) => b.level - a.level || Number(b.person.is_me) - Number(a.person.is_me) || a.person.name.localeCompare(b.person.name));
    const rows = found.map((row) => ({ ...row, place: 1 + found.filter((other) => other.level > row.level).length }));
    const leaders = rows.filter((row) => row.place === 1).map((row) => row.person), me = rows.find((row) => row.person.is_me);
    const mine = me?.place === 1 && rows.length > 1;
    const who = leaders[0].is_me ? "tú" : leaders[0].name;
    const text = rows.length === 1 ? `Solo ${who}`
      : mine ? (leaders.length === 1 ? "Mandas tú" : "Empatas en cabeza")
        : `${leaders.length === 1 ? `Manda ${who}` : `Empatan ${leaders.length} en cabeza`}${me ? `. Vas ${me.place}.º de ${rows.length}` : ""}`;
    return { name, rows, leaders, text, mine };
  }).sort((a, b) => b.rows.length - a.rows.length || a.name.localeCompare(b.name));
}
/** «Vas en cabeza en 3 de 12 músculos.»; solo cuentan los que entrena alguien más. */
export function groupMusclesLine(muscles: GroupMuscle[]): string {
  const shared = muscles.filter((m) => m.rows.length > 1), n = shared.filter((m) => m.mine).length;
  return shared.length ? `Vas en cabeza en ${n} de ${shared.length} ${shared.length === 1 ? "músculo" : "músculos"}.` : "Aún no entrenáis los mismos músculos.";
}

/** `null` si el servidor aún no tiene la función: no se enseña nada. */
export async function loadGroupMuscles(group: string): Promise<Record<string, MuscleRanks> | null> {
  const rpc = supabase.rpc.bind(supabase) as unknown as (fn: string, args: Record<string, unknown>) => PromiseLike<{ data: unknown; error: unknown }>;
  const { data, error } = await rpc("group_muscle_levels", { p_group: group });
  return error || !Array.isArray(data) ? null : Object.fromEntries((data as { user_id: string; levels: MuscleRanks }[]).map((row) => [row.user_id, row.levels]));
}
