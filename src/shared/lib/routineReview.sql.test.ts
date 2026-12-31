// @vitest-environment node
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { afterAll, beforeAll, expect, it } from "vitest";
import { PGlite } from "@electric-sql/pglite";

const sql = (name: string) => readFileSync(resolve(__dirname, `../../../supabase/migrations/${name}`), "utf8");
const [ADMIN, ANA] = [1, 2].map((n) => `00000000-0000-0000-0000-00000000000${n}`);
let db: PGlite;
beforeAll(async () => {
  db = new PGlite();
  await db.exec(`
    CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role; CREATE SCHEMA auth;
    CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
    GRANT USAGE ON SCHEMA auth TO authenticated, anon;
    CREATE TABLE auth.users (id uuid PRIMARY KEY);
    CREATE TYPE public.app_role AS ENUM ('admin', 'user');
    CREATE TABLE public.user_roles (user_id uuid, role public.app_role);
    CREATE FUNCTION public.has_role(_u uuid, _r public.app_role) RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER AS $$ SELECT EXISTS (SELECT 1 FROM public.user_roles WHERE user_id = _u AND role = _r) $$;
    CREATE TABLE public.profiles (user_id uuid PRIMARY KEY, name text, name_public boolean);
    CREATE TABLE public.day_completions (user_id uuid, completed_at date);
    CREATE TABLE public.notifications (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_id uuid, type text, title text, message text, read boolean DEFAULT false);
    CREATE TABLE public.routine_templates (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), name text, description text, days jsonb, cover_url text, is_public boolean DEFAULT false);
    INSERT INTO auth.users VALUES ('${ADMIN}'), ('${ANA}');
    INSERT INTO public.user_roles VALUES ('${ADMIN}', 'admin');
    INSERT INTO public.profiles VALUES ('${ADMIN}', 'Nico', true), ('${ANA}', 'Ana Ruiz', true);
  `);
  for (const file of ["20261228170000_friends.sql", "20261231100000_community_authors.sql", "20261231120000_share_routines.sql", "20261231130000_routine_review.sql"]) await db.exec(sql(file));
});
afterAll(() => db.close());
const as = async (user: string, query: string, params: unknown[] = []) => {
  await db.exec("RESET ROLE");
  await db.query("SELECT set_config('request.jwt.claim.sub', $1, false)", [user]);
  await db.exec("SET ROLE authenticated");
  try { return (await db.query(query, params)).rows; } finally { await db.exec("RESET ROLE"); }
};
const notices = async (user: string) => (await db.query<{ type: string; title: string; message: string }>("SELECT type, title, message FROM public.notifications WHERE user_id = $1", [user])).rows;
const publish = () => as(ANA, "SELECT public.publish_routine('r', 'Pierna', $1)", [JSON.stringify([{ day: "Lunes", exercises: [{ name: "Prensa", series: 3, reps: "10" }] }])]);

it("avisa al admin, exige un porqué para rechazar y se lo cuenta a quien la envió", async () => {
  await publish();
  expect(await notices(ADMIN)).toEqual([{ type: "routine_pending", title: "Rutina por revisar", message: "«Pierna», de Ana Ruiz. La tienes en Admin → Rutinas." }]);
  const id = (await db.query<{ id: string }>("SELECT id FROM public.routine_templates")).rows[0].id;
  await expect(as(ANA, "SELECT public.review_routine($1, true)", [id])).rejects.toThrow("not_allowed");
  await expect(as(ADMIN, "SELECT public.review_routine($1, false, ' ')", [id])).rejects.toThrow("note_required");
  await as(ADMIN, "SELECT public.review_routine($1, false, 'Le faltan ejercicios.')", [id]);
  expect(await notices(ANA)).toEqual([{ type: "routine_review", title: "Tu rutina «Pierna» no se ha publicado", message: "Le faltan ejercicios. Cámbialo y vuelve a enviarla cuando quieras." }]);
  await publish();
  expect(await notices(ADMIN)).toHaveLength(2);
  await as(ADMIN, "SELECT public.review_routine($1, true, 'Muy completa.')", [id]);
  expect((await notices(ANA))[1]).toEqual({ type: "routine_review", title: "Tu rutina «Pierna» ya está en Comunidad", message: "Muy completa." });
  await expect(as(ADMIN, "SELECT public.review_routine($1, true)", [id])).rejects.toThrow("not_in_review");
});
