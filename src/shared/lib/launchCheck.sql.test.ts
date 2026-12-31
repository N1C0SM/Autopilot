// @vitest-environment node
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { afterAll, beforeAll, expect, it } from "vitest";
import { PGlite } from "@electric-sql/pglite";

const sql = (name: string) => readFileSync(resolve(__dirname, `../../../supabase/migrations/${name}`), "utf8");
const id = (n: number) => `00000000-0000-0000-0000-00000000000${n}`;
const ADMIN = id(1), ANA = id(2);
interface Launch { version: string; ready: boolean; checks: Array<{ id: string; ok: boolean; detail: string }> }
let db: PGlite;
beforeAll(async () => {
  db = new PGlite();
  await db.exec(`
    CREATE ROLE anon; CREATE ROLE authenticated; CREATE SCHEMA auth;
    CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
    GRANT USAGE ON SCHEMA auth TO authenticated;
    CREATE TABLE auth.users (id uuid PRIMARY KEY);
    CREATE TYPE public.app_role AS ENUM ('admin', 'user');
    CREATE TABLE public.user_roles (user_id uuid, role public.app_role);
    CREATE FUNCTION public.has_role(_u uuid, _r public.app_role) RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER AS $$ SELECT EXISTS (SELECT 1 FROM public.user_roles WHERE user_id = _u AND role = _r) $$;
    CREATE TABLE public.settings (payment_mode text); INSERT INTO public.settings VALUES ('test');
    CREATE TABLE public.metrics_excluded_users (user_id uuid);
    CREATE TABLE public.day_completions (user_id uuid, completed_at date);
    CREATE TABLE public.notifications (user_id uuid, type text, title text, message text);
    CREATE TABLE public.roadmap_versions (id text PRIMARY KEY, is_current boolean);
    CREATE TABLE public.roadmap_items (id serial PRIMARY KEY, title text, version_id text, status text, evidence text DEFAULT '', updated_at timestamptz);
    INSERT INTO auth.users SELECT ('00000000-0000-0000-0000-00000000000' || n)::uuid FROM generate_series(1, 8) n;
    INSERT INTO public.user_roles VALUES ('${ADMIN}', 'admin');
    INSERT INTO public.roadmap_versions VALUES ('1.0', true), ('1.1', false);
    INSERT INTO public.roadmap_items (title, version_id, status) VALUES ('Seguimiento en sala', '1.0', 'done'), ('Suscripción Plus y cuenta gratuita', '1.0', 'idea'),
      ('Estabilidad para publicación oficial', '1.0', 'idea'), ('Otra cosa', '1.1', 'idea');
  `);
  for (const file of ["20261231140000_user_challenges.sql", "20261231150000_launch_check.sql"]) await db.exec(sql(file));
});
afterAll(() => db.close());
const as = async (user: string, query: string, params: unknown[] = []) => {
  await db.query("SELECT set_config('request.jwt.claim.sub', $1, false)", [user]);
  await db.exec("SET ROLE authenticated");
  try { return (await db.query(query, params)).rows; } finally { await db.exec("RESET ROLE"); }
};
const check = async (apple: boolean | null = null) => (await as(ADMIN, "SELECT public.check_launch($1) r", [apple]) as Array<{ r: Launch }>)[0].r;
const notices = async () => (await db.query("SELECT * FROM public.notifications")).rows.length;

it("solo un admin puede comprobarlo, y empieza diciendo lo que falta", async () => {
  await expect(as(ANA, "SELECT public.check_launch(true)")).rejects.toThrow("not_allowed");
  const launch = await check();
  expect(launch.ready).toBe(false);
  expect(launch.checks.map((c) => [c.id, c.ok])).toEqual([["scope", true], ["web", false], ["apple", false], ["people", false]]);
  expect(launch.checks[3].detail).toBe("0 de 5 personas han entrenado 3 días o más este mes");
});

it("avisa una vez cuando se cumple todo, y otra si se pierde y se recupera", async () => {
  await db.exec("UPDATE public.settings SET payment_mode = 'live'; INSERT INTO public.day_completions SELECT ('00000000-0000-0000-0000-00000000000' || n)::uuid, current_date - d FROM generate_series(1, 6) n, generate_series(0, 2) d;");
  expect((await check()).ready).toBe(false);
  expect((await check(true)).ready).toBe(true);
  expect(await notices()).toBe(1);
  // La web no sabe lo de Apple: vale lo último que dijo el iPhone, y no se repite el aviso.
  expect((await check()).ready).toBe(true);
  expect(await notices()).toBe(1);
  expect((await db.query("SELECT count(*)::int n FROM public.roadmap_items WHERE version_id = '1.0' AND status = 'done'")).rows).toEqual([{ n: 3 }]);
  await db.exec("INSERT INTO public.roadmap_items (title, version_id, status) VALUES ('Una más', '1.0', 'idea')");
  const more = await check();
  expect([more.ready, more.checks[0].detail]).toEqual([false, "Falta: Una más"]);
  await db.exec("UPDATE public.roadmap_items SET status = 'done' WHERE title = 'Una más'");
  await check();
  expect(await notices()).toBe(2);
});

it("los retos de cada uno solo los ve y los cambia su dueño", async () => {
  await as(ANA, "INSERT INTO public.user_challenges (user_id, items) VALUES ($1, '[]')", [ANA]);
  expect(await as(ADMIN, "SELECT * FROM public.user_challenges")).toEqual([]);
  await expect(as(ADMIN, "INSERT INTO public.user_challenges (user_id) VALUES ($1)", [id(3)])).rejects.toThrow();
});
