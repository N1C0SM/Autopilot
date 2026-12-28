// deno-lint-ignore no-explicit-any
// eslint-disable-next-line @typescript-eslint/no-explicit-any
type AdminClient = { from: (table: string) => any };

/**
 * Apunta un uso de `key` y dice si sigue dentro del límite. Primero apunta y luego cuenta: varias
 * peticiones a la vez no se cuelan. Si no se puede comprobar, no pasa (protege el gasto de IA).
 */
export async function withinLimit(admin: AdminClient, key: string, limit: number, windowSeconds: number): Promise<boolean> {
  const { error: insertError } = await admin.from("rate_limits").insert({ key });
  if (insertError) return false;
  const since = new Date(Date.now() - windowSeconds * 1000).toISOString();
  const { count, error } = await admin.from("rate_limits")
    .select("id", { count: "exact", head: true }).eq("key", key).gte("created_at", since);
  return !error && (count ?? 0) <= limit;
}
