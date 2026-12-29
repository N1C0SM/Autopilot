// @vitest-environment node
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { afterAll, beforeAll, expect, it } from "vitest";
import { PGlite } from "@electric-sql/pglite";

const sql = (name: string) => readFileSync(resolve(__dirname, `../../../supabase/migrations/${name}`), "utf8");
const [ME, ANA, LUIS, OTHER] = [1, 2, 3, 4].map((n) => `00000000-0000-0000-0000-00000000000${n}`);
let db: PGlite;

beforeAll(async () => {
  db = new PGlite();
  await db.exec(`
    CREATE ROLE anon; CREATE ROLE authenticated; CREATE SCHEMA auth;
    CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
    GRANT USAGE ON SCHEMA auth TO authenticated, anon;
    CREATE TABLE auth.users (id uuid PRIMARY KEY);
    CREATE TABLE public.profiles (user_id uuid PRIMARY KEY, name text, name_public boolean);
    CREATE TABLE public.day_completions (user_id uuid, completed_at date);
    INSERT INTO auth.users VALUES ('${ME}'), ('${ANA}'), ('${LUIS}'), ('${OTHER}');
    INSERT INTO public.profiles VALUES ('${ME}', 'Nico Pérez', false), ('${ANA}', 'Ana Ruiz', true), ('${LUIS}', 'Luis Gil', false), ('${OTHER}', 'Eva', true);
  `);
  await db.exec(sql("20261228170000_friends.sql"));
  await db.exec(sql("20261229130000_friend_ranking.sql"));
  await db.exec(`
    INSERT INTO public.friendships VALUES ('${ME}', '${ANA}'), ('${ME}', '${LUIS}'), ('${ANA}', '${OTHER}');
    INSERT INTO public.day_completions
      SELECT u.id::uuid, date_trunc('week', current_date::timestamp)::date + u.shift
      FROM (VALUES ('${ANA}', 0), ('${ANA}', 0), ('${ME}', -1), ('${LUIS}', -7), ('${OTHER}', 0)) AS u(id, shift);
  `);
});
afterAll(() => db.close());

const ranking = async (user: string | null) => {
  await db.exec("RESET ROLE");
  await db.query("SELECT set_config('request.jwt.claim.sub', $1, false)", [user ?? ""]);
  await db.exec(user ? "SET ROLE authenticated" : "SET ROLE anon");
  return (await db.query<{ name: string; workouts: number; is_me: boolean }>("SELECT name, workouts, is_me FROM public.get_friend_ranking()")).rows;
};

it("ordena por días entrenados desde el lunes, sin repetir día, y te incluye", async () => {
  expect(await ranking(ME)).toEqual([
    { name: "Ana", workouts: 1, is_me: false },
    { name: "Nico", workouts: 0, is_me: true },
    { name: "L.", workouts: 0, is_me: false },
  ]);
});

it("no enseña a quien no es tu amigo ni responde sin sesión", async () => {
  expect((await ranking(LUIS)).map((r) => r.name)).toEqual(["Luis", "N."]);
  await expect(ranking(null)).rejects.toThrow();
});
