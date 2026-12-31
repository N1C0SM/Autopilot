// @vitest-environment node
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { afterAll, beforeAll, expect, it } from "vitest";
import { PGlite } from "@electric-sql/pglite";

const sql = (name: string) => readFileSync(resolve(__dirname, `../../../supabase/migrations/${name}`), "utf8");
const [NICO, ANA, EVA] = [1, 2, 3].map((n) => `00000000-0000-0000-0000-00000000000${n}`);
let db: PGlite;
const as = async (who: string | null, query: string) => {
  await db.exec(`SELECT set_config('request.jwt.claim.sub', '${who ?? ""}', false); SET ROLE ${who ? "authenticated" : "anon"};`);
  try { return (await db.query<Record<string, unknown>>(query)).rows; } finally { await db.exec("RESET ROLE"); }
};
type Show = { medals: string[] | null; routines: { key: string; name: string; days: { day_title: string }[] }[] | null };
const show = async (who: string, friend = NICO) => (await as(who, `SELECT public.get_friend_showcase('${friend}') v`))[0].v as Show | null;
const day = (id: string, name: string, title: string) => ({ day: "Lunes", routine_id: id, routine_name: name, day_title: title, exercises: [{ name: "Press banca", series: 3, reps: "10", weight: "87" }] });

beforeAll(async () => {
  db = new PGlite();
  await db.exec(`
    CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role; CREATE SCHEMA auth;
    CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
    GRANT USAGE ON SCHEMA auth TO authenticated, anon;
    CREATE TABLE auth.users (id uuid PRIMARY KEY);
    CREATE TYPE public.app_role AS ENUM ('admin', 'user');
    CREATE FUNCTION public.has_role(_u uuid, _r public.app_role) RETURNS boolean LANGUAGE sql STABLE AS $$ SELECT false $$;
    CREATE TABLE public.profiles (user_id uuid PRIMARY KEY, name text, name_public boolean, avatar_public boolean, avatar_url text);
    CREATE TABLE public.day_completions (user_id uuid, completed_at date);
    CREATE TABLE public.routine_templates (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), name text, description text, days jsonb, cover_url text, is_public boolean DEFAULT false);
    CREATE TABLE public.training_plan (user_id uuid, workouts_json jsonb, routines_json jsonb);
    INSERT INTO auth.users VALUES ('${NICO}'), ('${ANA}'), ('${EVA}');
    INSERT INTO public.profiles VALUES ('${NICO}', 'Nico', true), ('${ANA}', 'Ana', true), ('${EVA}', 'Eva', true);
  `);
  for (const file of ["20261228170000_friends.sql", "20261231100000_community_authors.sql", "20261231120000_share_routines.sql", "20261231220000_routine_links.sql", "20261231236000_friend_showcase.sql"]) await db.exec(sql(file));
  await db.exec(`INSERT INTO public.friendships VALUES ('${NICO}', '${ANA}')`);
  await db.query("INSERT INTO public.training_plan VALUES ($1, '[]', $2), ($3, $4, '[]')", [NICO, JSON.stringify([day("r1", "PPL", "Push"), day("r1", "PPL", "Pull"), day("r2", "Full", "A")]), ANA, JSON.stringify([day("", "", "Lunes")])]);
}, 60_000);
afterAll(() => db.close());

it("apagado hasta que lo enciendes, y cada cosa por su lado", async () => {
  await as(NICO, `SELECT public.set_my_medals('["s1", "f_bestia"]')`);
  expect(await as(NICO, "SELECT * FROM public.my_showcase()")).toEqual([{ medals_public: false, routines_public: false }]);
  expect(await show(ANA)).toEqual({ medals: null, routines: null });
  await as(NICO, "SELECT public.set_my_showcase(true, false)");
  expect(await show(ANA)).toEqual({ medals: ["f_bestia", "s1"], routines: null });
});

it("las medallas se suman; las rutinas salen agrupadas y sin kilos", async () => {
  await as(NICO, `SELECT public.set_my_medals('["s2", "<b>"]')`);
  await as(NICO, "SELECT public.set_my_showcase(true, true)");
  const seen = await show(ANA);
  expect(seen?.medals).toEqual(["f_bestia", "s1", "s2"]);
  expect(seen?.routines?.map((r) => [r.key, r.name, r.days.map((d) => d.day_title)])).toEqual([["r1", "PPL", ["Push", "Pull"]], ["r2", "Full", ["A"]]]);
  expect(JSON.stringify(seen)).not.toContain("87");
});

it("solo entre amigos, y la rutina espera en Entreno", async () => {
  expect(await show(EVA)).toBeNull();
  const claim = async (who: string, key: string) => (await as(who, `SELECT public.claim_friend_routine('${NICO}', '${key}') v`))[0].v;
  expect(await claim(EVA, "r1")).toBe("missing");
  expect(await claim(ANA, "nada")).toBe("missing");
  expect(await claim(ANA, "r1")).toBe("added");
  expect(await as(ANA, "SELECT from_name, name FROM public.my_shared_routines()")).toEqual([{ from_name: "Nico", name: "PPL" }]);
  await as(NICO, "SELECT public.set_my_showcase(true, false)");
  expect(await claim(ANA, "r2")).toBe("missing");
  // Sin rutinas guardadas, la de su semana.
  await as(ANA, "SELECT public.set_my_showcase(false, true)");
  expect((await show(NICO, ANA))?.routines?.map((r) => r.name)).toEqual(["Su semana"]);
  await expect(as(null, `SELECT public.get_friend_showcase('${NICO}')`)).rejects.toThrow();
  await expect(as(ANA, "SELECT * FROM public.friend_showcase")).rejects.toThrow();
  await expect(as(ANA, `SELECT * FROM public.showcase_routines('${NICO}')`)).rejects.toThrow();
});
