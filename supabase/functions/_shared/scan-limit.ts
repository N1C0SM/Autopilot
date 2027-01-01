/** Free: un escáner cada cuatro semanas (`scanLimit.ts` en la web, `FreeScan` en la app). Cada análisis cuesta IA, y en menos tiempo el físico no cambia. */
export const FREE_SCAN_DAYS = 28;
// deno-lint-ignore no-explicit-any
// eslint-disable-next-line @typescript-eslint/no-explicit-any
type Db = { from: (table: string) => any };
const doneKey = (userId: string) => `scan-free:${userId}`;

export const nextFreeScan = (dates: readonly (string | null | undefined)[], now = Date.now()): string | null => {
  // Una fecha del futuro no alarga la espera.
  const last = Math.max(0, ...dates.map((date) => Math.min(now, Date.parse(date ?? "") || 0)));
  const next = last + FREE_SCAN_DAYS * 86_400_000;
  return last && next > now ? new Date(next).toISOString() : null;
};

/** Cuándo le toca el siguiente; `null`, ya puede. Borrar el análisis guardado no lo adelanta. Las estimaciones sin foto no cuentan; si no se puede leer, no se bloquea a nadie. */
export async function freeScanAt(db: Db, userId: string): Promise<string | null> {
  const [{ data: done }, { data: saved }] = await Promise.all([
    db.from("rate_limits").select("created_at").eq("key", doneKey(userId)).order("created_at", { ascending: false }).limit(1),
    db.from("scan_history").select("taken_at, estimated:result->>estimated").eq("user_id", userId).order("taken_at", { ascending: false }).limit(20),
  ]);
  const real = ((saved ?? []) as { taken_at: string; estimated: string | null }[]).find((row) => row.estimated !== "true");
  return nextFreeScan([done?.[0]?.created_at, real?.taken_at]);
}
/** Solo cuando el análisis ha salido bien. */
export const markFreeScan = (db: Db, userId: string) => db.from("rate_limits").insert({ key: doneKey(userId) });
