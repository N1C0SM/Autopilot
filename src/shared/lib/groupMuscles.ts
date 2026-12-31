import { supabase } from "@/shared/integrations/supabase/client";
import { overallRank, type MuscleRanks } from "@/shared/lib/muscleRanks";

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

const BACK = new Set(["Espalda", "Dorsales", "Trapecios", "Romboides", "Lumbares", "Glúteos", "Isquiotibiales", "Gemelos"]);
/** Lo que lleva la imagen del grupo por cada lado del cuerpo (`GroupMuscle.sides` en la app). */
export interface GroupSide { back: boolean; people: { name: string; ranks: MuscleRanks; level: number | null }[]; wins: { muscle: string; who: string }[] }

/** Un lado por imagen, primero el que más entrenáis; hasta seis personas, tú siempre, las que más músculos mandan. */
export function groupSides<P extends MusclePerson>(people: P[], levels: Record<string, MuscleRanks>): GroupSide[] {
  const muscles = groupMuscles(people, levels).filter((m) => m.rows.length > 1 || people.length === 1);
  const led = (p: P) => muscles.filter((m) => m.leaders.includes(p)).length;
  const shown = [...people].sort((a, b) => Number(b.is_me) - Number(a.is_me) || led(b) - led(a) || a.name.localeCompare(b.name)).slice(0, 6)
    .map((p) => { const ranks = levels[p.user_id] ?? {}; return { name: p.name, ranks, level: overallRank(ranks) }; });
  const trained = [...new Set(shown.flatMap((p) => Object.keys(p.ranks)))];
  return [false, true].map((back) => ({
    back, people: shown, wins: muscles.filter((m) => BACK.has(m.name) === back).slice(0, 6).map((m) => ({ muscle: m.name, who: m.leaders.length === 1 ? m.leaders[0].name : "Empate" })),
  })).filter((side) => trained.some((name) => BACK.has(name) === side.back))
    .sort((a, b) => trained.filter((name) => BACK.has(name) === b.back).length - trained.filter((name) => BACK.has(name) === a.back).length);
}

/** `null` si el servidor aún no tiene la función: no se enseña nada. */
export async function loadGroupMuscles(group: string): Promise<Record<string, MuscleRanks> | null> {
  const rpc = supabase.rpc.bind(supabase) as unknown as (fn: string, args: Record<string, unknown>) => PromiseLike<{ data: unknown; error: unknown }>;
  const { data, error } = await rpc("group_muscle_levels", { p_group: group });
  return error || !Array.isArray(data) ? null : Object.fromEntries((data as { user_id: string; levels: MuscleRanks }[]).map((row) => [row.user_id, row.levels]));
}
