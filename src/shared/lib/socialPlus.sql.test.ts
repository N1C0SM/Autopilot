// @vitest-environment node
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { afterAll, beforeAll, expect, it } from "vitest";
import { PGlite } from "@electric-sql/pglite";

const sql = (name: string) => readFileSync(resolve(__dirname, `../../../supabase/migrations/${name}`), "utf8");
const [NICO, ANA, LUIS] = [1, 2, 3].map((n) => `00000000-0000-0000-0000-00000000000${n}`);
let db: PGlite, group = "";
const as = async (who: string | null, query: string) => {
  await db.exec(`SELECT set_config('request.jwt.claim.sub', '${who ?? ""}', false); SET ROLE ${who ? "authenticated" : "anon"};`);
  try { return (await db.query<Record<string, unknown>>(query)).rows; } finally { await db.exec("RESET ROLE"); }
};
const value = async (who: string, call: string) => (await as(who, `SELECT public.${call} v`))[0].v;
type Ranking = { plus: boolean; rows: { user_id: string; week: number; month: number; total: number; last_week: number }[] };
const ranking = async (who: string, id: string | null = null) => await value(who, id ? `social_ranking('${id}', '2026-12-30')` : "social_ranking(NULL, '2026-12-30')") as Ranking;

beforeAll(async () => {
  db = new PGlite();
  await db.exec(`
    CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role; CREATE SCHEMA auth;
    CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
    GRANT USAGE ON SCHEMA auth TO authenticated, anon;
    CREATE TABLE auth.users (id uuid PRIMARY KEY);
    CREATE TYPE public.app_role AS ENUM ('admin', 'user');
    CREATE FUNCTION public.has_role(_u uuid, _r public.app_role) RETURNS boolean LANGUAGE sql STABLE AS $$ SELECT false $$;
    CREATE TABLE public.user_roles (user_id uuid, role public.app_role);
    CREATE TABLE public.profiles (user_id uuid PRIMARY KEY, name text, name_public boolean, avatar_public boolean, avatar_url text, plus boolean);
    CREATE FUNCTION public.has_active_nutrition_access(_u uuid) RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER AS $$ SELECT coalesce((SELECT plus FROM public.profiles WHERE user_id = _u), false) $$;
    CREATE FUNCTION public.get_free_campaign() RETURNS boolean LANGUAGE sql STABLE AS $$ SELECT false $$;
    CREATE TABLE public.day_completions (user_id uuid, completed_at date);
    CREATE TABLE public.notifications (user_id uuid, type text, title text, message text);
    CREATE TABLE public.routine_templates (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), name text, description text, days jsonb, cover_url text, is_public boolean DEFAULT false);
    INSERT INTO auth.users VALUES ('${NICO}'), ('${ANA}'), ('${LUIS}');
    INSERT INTO public.user_roles VALUES ('${LUIS}', 'admin');
    INSERT INTO public.profiles VALUES ('${NICO}', 'Nico', true, true, null, true), ('${ANA}', 'Ana', true, true, null, false), ('${LUIS}', 'Luis', true, true, null, false);
  `);
  for (const file of ["20261228170000_friends.sql", "20261229130000_friend_ranking.sql", "20261229213000_friend_muscle_levels.sql", "20261231100000_community_authors.sql", "20261231120000_share_routines.sql", "20261231200000_user_feedback.sql",
    "20261231210000_usernames.sql", "20261231220000_routine_links.sql", "20261231230000_friend_groups.sql", "20261231233000_group_muscle_levels.sql", "20261231234000_group_admins.sql", "20261231235000_group_social.sql", "20261231237000_social_plus.sql"]) await db.exec(sql(file));
  // current_date no vale: el ranking acota la fecha a la de hoy, así que se cuenta desde ella.
  await db.exec(`INSERT INTO public.friendships VALUES ('${NICO}', '${ANA}'), ('${NICO}', '${LUIS}');`);
  for (const who of [NICO, ANA, LUIS]) await value(who, "my_username()");
  group = String(await value(NICO, `create_friend_group('Gym', ARRAY['${ANA}','${LUIS}']::uuid[])`));
  for (const who of [ANA, LUIS]) await value(who, `answer_group_invite('${group}', true)`);
  await value(ANA, `set_my_muscle_levels('{"Pecho": 3}')`);
}, 60_000);
afterAll(() => db.close());

it("sin Plus no viaja ninguna cifra; con Plus, semana, mes, siempre y la semana pasada", async () => {
  await db.exec(`INSERT INTO public.day_completions SELECT '${ANA}', d FROM (VALUES (date_trunc('week', current_date::timestamp)::date), (date_trunc('week', current_date::timestamp)::date), (date_trunc('week', current_date::timestamp)::date - 1), (date '2020-01-01')) v(d)`);
  expect(await value(ANA, `social_ranking('${group}')`)).toEqual({ plus: false, rows: [] });
  const list = await value(NICO, `social_ranking('${group}')`) as Ranking;
  expect(list.rows).toHaveLength(3);
  expect(list.rows.find((r) => r.user_id === ANA)).toMatchObject({ week: 1, total: 3, last_week: 1 });
  expect((await ranking(NICO)).rows).toHaveLength(3);
  expect((await as(NICO, "SELECT * FROM public.get_friend_ranking()"))).toHaveLength(3);
  expect((await as(ANA, "SELECT * FROM public.get_friend_ranking()"))).toHaveLength(0);
});

it("comparar músculos pide Plus; el grupo se ve igual", async () => {
  expect(await value(NICO, `get_friend_muscle_levels('${ANA}')`)).toEqual({ Pecho: 3 });
  expect(await value(ANA, `get_friend_muscle_levels('${NICO}')`)).toBeNull();
  expect(await as(NICO, `SELECT * FROM public.group_muscle_levels('${group}')`)).toHaveLength(3);
  expect(await as(ANA, `SELECT * FROM public.group_muscle_levels('${group}')`)).toHaveLength(0);
  expect((await as(ANA, "SELECT people FROM public.my_friend_groups()"))[0].people).toHaveLength(3);
});

it("bloquear corta la amistad, os esconde en el grupo y no deja volver a pedirla", async () => {
  expect(await value(NICO, `block_user('${ANA}')`)).toBe(true);
  expect((await db.query(`SELECT 1 FROM public.friendships WHERE user_a = '${NICO}' AND user_b = '${ANA}'`)).rows).toHaveLength(0);
  for (const who of [NICO, ANA]) expect((await as(who, "SELECT people FROM public.my_friend_groups()"))[0].people).toHaveLength(2);
  expect((await value(NICO, `social_ranking('${group}')`) as Ranking).rows).toHaveLength(2);
  expect(await value(ANA, "request_friend('nico')")).toBe("sent");
  expect(await as(NICO, "SELECT * FROM public.my_friend_requests()")).toEqual([]);
  const days = JSON.stringify([{ day: "Lunes", day_title: "Push", exercises: [{ name: "Press banca", series: 3, reps: "10" }] }]);
  expect(await value(ANA, `share_routine_with_group('${group}', 'PPL', '${days}')`)).toBe(1);
  expect(await as(NICO, "SELECT * FROM public.my_shared_routines()")).toEqual([]);
  expect(await as(NICO, "SELECT name FROM public.my_blocks()")).toEqual([{ name: "@ana" }]);
  expect(await value(NICO, `block_user('${ANA}', false)`)).toBe(true);
  expect(await value(ANA, "request_friend('nico')")).toBe("sent");
  expect(await as(NICO, "SELECT * FROM public.my_friend_requests()")).toHaveLength(1);
});

it("una denuncia llega a los admins con quién es, y solo de grupos en los que estás", async () => {
  expect(await value(NICO, `report_abuse('offensive', 'La foto', '${ANA}', '${group}')`)).toBe(true);
  const [row] = (await db.query<{ kind: string; reason: string; message: string }>("SELECT kind, reason, message FROM public.user_feedback")).rows;
  expect(row).toMatchObject({ kind: "report", reason: "offensive" });
  expect(row.message).toMatch(/^@ana \(.*\) · Grupo «Gym» \(.*\)\nLa foto$/);
  expect((await db.query("SELECT 1 FROM public.notifications WHERE title = 'Nueva denuncia'")).rows).toHaveLength(1);
  expect(await value(NICO, "report_abuse('offensive')")).toBe(false);
  expect(await value(NICO, `report_abuse('raro', '', '${ANA}')`)).toBe(false);
});

it("sin sesión nada responde y lo interno no se llama", async () => {
  await expect(as(null, "SELECT public.social_ranking()")).rejects.toThrow();
  for (const call of ["has_social_plus()", `are_blocked('${NICO}', '${ANA}')`, "friend_ranking_all(current_date)", "friend_groups_all(current_date)"]) await expect(as(NICO, `SELECT public.${call}`)).rejects.toThrow();
  await expect(as(NICO, "SELECT * FROM public.user_blocks")).rejects.toThrow();
});
