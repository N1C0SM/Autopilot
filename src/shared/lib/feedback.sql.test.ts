// @vitest-environment node
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { afterAll, beforeAll, expect, it } from "vitest";
import { PGlite } from "@electric-sql/pglite";

const id = (n: number) => `00000000-0000-0000-0000-00000000000${n}`;
const ADMIN = id(1), ANA = id(2);
let db: PGlite;
const as = async <T,>(who: string, sql: string) => {
  await db.exec(`SELECT set_config('request.jwt.claim.sub', '${who}', false); SET ROLE authenticated;`);
  try { return (await db.query<T>(sql)).rows; } finally { await db.exec("RESET ROLE"); }
};
beforeAll(async () => {
  db = new PGlite();
  await db.exec(`
    CREATE ROLE anon; CREATE ROLE authenticated; CREATE SCHEMA auth;
    CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
    GRANT USAGE ON SCHEMA auth TO authenticated;
    CREATE TABLE auth.users (id uuid PRIMARY KEY); INSERT INTO auth.users VALUES ('${ADMIN}'), ('${ANA}');
    CREATE TYPE public.app_role AS ENUM ('admin', 'user');
    CREATE TABLE public.user_roles (user_id uuid, role public.app_role); INSERT INTO public.user_roles VALUES ('${ADMIN}', 'admin');
    CREATE FUNCTION public.has_role(_u uuid, _r public.app_role) RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER AS $$ SELECT EXISTS (SELECT 1 FROM public.user_roles WHERE user_id = _u AND role = _r) $$;
    CREATE TABLE public.notifications (user_id uuid, type text, title text, message text);
  `);
  await db.exec(readFileSync(resolve(__dirname, "../../../supabase/migrations/20261231200000_user_feedback.sql"), "utf8"));
}, 60_000);
afterAll(() => db.close());

it("cada uno escribe lo suyo, solo el admin lo lee y le avisa", async () => {
  expect(await as(ANA, "SELECT public.send_feedback('idea', NULL, '  Más colores  ') ok")).toEqual([{ ok: true }]);
  expect(await as(ANA, "SELECT public.send_feedback('cancel', 'price') ok")).toEqual([{ ok: true }]);
  expect(await as(ANA, "SELECT public.send_feedback('idea') ok")).toEqual([{ ok: false }]);
  expect(await as(ANA, "SELECT * FROM public.user_feedback")).toHaveLength(0);
  await expect(as(ANA, `INSERT INTO public.user_feedback (user_id, kind, message) VALUES ('${ADMIN}', 'idea', 'x')`)).rejects.toThrow();
  expect(await as(ADMIN, "SELECT kind, reason, message FROM public.user_feedback ORDER BY kind")).toEqual([
    { kind: "cancel", reason: "price", message: "" }, { kind: "idea", reason: null, message: "Más colores" },
  ]);
  await as(ADMIN, "UPDATE public.user_feedback SET read_at = now()");
  await expect(as(ADMIN, "UPDATE public.user_feedback SET message = 'otro'")).rejects.toThrow();
  expect((await db.query("SELECT user_id, type FROM public.notifications")).rows).toEqual([{ user_id: ADMIN, type: "feedback" }, { user_id: ADMIN, type: "feedback" }]);
});
it("diez al día como mucho", async () => {
  for (let i = 0; i < 8; i++) await as(ANA, "SELECT public.send_feedback('bug', NULL, 'falla')");
  await expect(as(ANA, "SELECT public.send_feedback('bug', NULL, 'falla')")).rejects.toThrow(/too_many/);
});
