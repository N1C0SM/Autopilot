// @vitest-environment node
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { afterAll, beforeAll, expect, it } from "vitest";
import { PGlite } from "@electric-sql/pglite";

const sql = (name: string) => readFileSync(resolve(__dirname, `../../../supabase/migrations/${name}`), "utf8");
const [NICO, ANA, LUIS, EVA] = [1, 2, 3, 4].map((n) => `00000000-0000-0000-0000-00000000000${n}`);
let db: PGlite;
const as = async (who: string | null, query: string) => {
  await db.exec(`SELECT set_config('request.jwt.claim.sub', '${who ?? ""}', false); SET ROLE ${who ? "authenticated" : "anon"};`);
  try { return (await db.query<Record<string, unknown>>(query)).rows; } finally { await db.exec("RESET ROLE"); }
};
const value = async (who: string, call: string) => (await as(who, `SELECT public.${call} v`))[0].v;
type Group = { id: string; name: string; mine: boolean; joined: boolean; from_name: string | null; size: number; people: { name: string; workouts: number; avatar_url: string | null }[]; waiting: string[] };
const groups = async (who: string) => (await as(who, "SELECT * FROM public.my_friend_groups()")) as unknown as Group[];
let id = "";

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
    CREATE TABLE public.notifications (user_id uuid, type text, title text, message text);
    INSERT INTO auth.users VALUES ('${NICO}'), ('${ANA}'), ('${LUIS}'), ('${EVA}');
    INSERT INTO public.profiles VALUES ('${NICO}', 'Nico San', true, true, 'n.png'), ('${ANA}', 'Ana Ruiz', true, false, 'a.png'), ('${LUIS}', 'Luis Gil', false, false, 'x?t=1&m=pantera'), ('${EVA}', 'Eva', true, true, 'e.png');
  `);
  for (const file of ["20261228170000_friends.sql", "20261231210000_usernames.sql", "20261231230000_friend_groups.sql"]) await db.exec(sql(file));
  await db.exec(`INSERT INTO public.friendships VALUES ('${NICO}', '${ANA}'), ('${NICO}', '${LUIS}'), ('${ANA}', '${EVA}');
    INSERT INTO public.day_completions VALUES ('${ANA}', date_trunc('week', current_date::timestamp)::date), ('${LUIS}', date_trunc('week', current_date::timestamp)::date - 1);`);
  for (const who of [NICO, ANA, LUIS, EVA]) await value(who, "my_username()");
}, 60_000);
afterAll(() => db.close());

it("crear invita solo a tus amigos, y hasta aceptar solo se ve el nombre", async () => {
  id = String(await value(NICO, `create_friend_group('  Los del gym ', ARRAY['${ANA}','${LUIS}','${EVA}']::uuid[])`));
  expect(await groups(NICO)).toMatchObject([{ name: "Los del gym", mine: true, joined: true, size: 1, waiting: expect.arrayContaining([ANA, LUIS]) }]);
  expect((await groups(NICO))[0].waiting).toHaveLength(2);
  expect(await groups(ANA)).toMatchObject([{ joined: false, mine: false, from_name: "Nico", size: 1, people: [], waiting: [] }]);
  expect(await groups(EVA)).toEqual([]);
  expect((await db.query("SELECT title FROM public.notifications WHERE type = 'group_invite'")).rows).toHaveLength(2);
});

it("al aceptar, el ranking; quien no enseña su nombre sale con su usuario", async () => {
  expect(await value(ANA, `answer_group_invite('${id}', true)`)).toBe(true);
  expect(await value(LUIS, `answer_group_invite('${id}', true)`)).toBe(true);
  const [group] = await groups(ANA);
  expect(group.people.map((p) => [p.name, p.workouts])).toEqual([["Ana", 1], ["@luis", 0], ["Nico", 0]]);
  expect(group.people.map((p) => p.avatar_url)).toEqual(["a.png", "x?t=1&m=pantera", "n.png"]);
});

it("cualquiera de dentro invita a un amigo suyo; decir que no es para siempre", async () => {
  expect(await value(EVA, `invite_to_group('${id}', ARRAY['${ANA}']::uuid[])`)).toBe(false);
  expect(await value(ANA, `invite_to_group('${id}', ARRAY['${EVA}']::uuid[])`)).toBe(true);
  expect(await value(EVA, `answer_group_invite('${id}', false)`)).toBe(true);
  await value(ANA, `invite_to_group('${id}', ARRAY['${EVA}']::uuid[])`);
  expect(await groups(EVA)).toEqual([]);
  expect(await value(EVA, `answer_group_invite('${id}', true)`)).toBe(false);
});

it("solo quien lo lleva cambia el nombre o quita a alguien; al irse, pasa al siguiente", async () => {
  expect(await value(ANA, `rename_friend_group('${id}', 'Otro')`)).toBe(false);
  expect(await value(NICO, `rename_friend_group('${id}', 'Gym')`)).toBe(true);
  expect(await value(ANA, `leave_friend_group('${id}', '${LUIS}')`)).toBe(false);
  expect(await value(NICO, `leave_friend_group('${id}', '${LUIS}')`)).toBe(true);
  expect(await value(NICO, `leave_friend_group('${id}')`)).toBe(true);
  expect(await groups(ANA)).toMatchObject([{ name: "Gym", mine: true, size: 1 }]);
  expect(await value(ANA, `leave_friend_group('${id}')`)).toBe(true);
  expect((await db.query("SELECT 1 FROM public.friend_groups")).rows).toHaveLength(0);
});

it("sin sesión no responde, y las tablas no se leen", async () => {
  await expect(as(null, "SELECT * FROM public.my_friend_groups()")).rejects.toThrow();
  await expect(as(NICO, "SELECT * FROM public.friend_group_members")).rejects.toThrow();
  await expect(as(NICO, `SELECT public.friend_group_owner('${id}')`)).rejects.toThrow();
});
