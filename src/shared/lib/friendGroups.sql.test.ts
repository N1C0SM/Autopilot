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
  for (const file of ["20261228170000_friends.sql", "20261229213000_friend_muscle_levels.sql", "20261231210000_usernames.sql", "20261231230000_friend_groups.sql", "20261231233000_group_muscle_levels.sql", "20261231234000_group_admins.sql"]) await db.exec(sql(file));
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

it("el nivel por músculo, solo entre quienes están dentro", async () => {
  await value(NICO, "ensure_friend_code()").catch(() => undefined);
  await db.exec(`INSERT INTO public.friend_codes (user_id, code) VALUES ('${ANA}', 'ANAANA') ON CONFLICT DO NOTHING; UPDATE public.friend_codes SET muscle_levels = '{"Pecho": 3}' WHERE user_id = '${ANA}'`);
  const rows = await as(LUIS, `SELECT * FROM public.group_muscle_levels('${id}')`);
  expect(rows).toHaveLength(3);
  expect(rows.find((row) => row.user_id === ANA)?.levels).toEqual({ Pecho: 3 });
  expect(await as(EVA, `SELECT * FROM public.group_muscle_levels('${id}')`)).toEqual([]);
  await expect(as(null, `SELECT * FROM public.group_muscle_levels('${id}')`)).rejects.toThrow();
});

const admins = async (who: string) => (await groups(who))[0].people.filter((p) => (p as unknown as { is_admin: boolean }).is_admin).map((p) => p.name).sort();

it("solo un administrador añade gente; decir que no es para siempre", async () => {
  expect(await admins(NICO)).toEqual(["Nico"]);
  expect(await value(ANA, `invite_to_group('${id}', ARRAY['${EVA}']::uuid[])`)).toBe(false);
  expect(await value(ANA, `set_group_admin('${id}', '${ANA}', true)`)).toBe(false);
  expect(await value(NICO, `set_group_admin('${id}', '${ANA}', true)`)).toBe(true);
  expect(await admins(LUIS)).toEqual(["Ana", "Nico"]);
  expect(await value(ANA, `invite_to_group('${id}', ARRAY['${EVA}']::uuid[])`)).toBe(true);
  expect((await groups(NICO))[0]).toMatchObject({ pending: [{ name: "Eva" }] });
  expect(await as(EVA, `SELECT * FROM public.group_muscle_levels('${id}')`)).toEqual([]);
  expect(await value(EVA, `answer_group_invite('${id}', false)`)).toBe(true);
  await value(ANA, `invite_to_group('${id}', ARRAY['${EVA}']::uuid[])`);
  expect(await groups(EVA)).toEqual([]);
  expect(await value(EVA, `answer_group_invite('${id}', true)`)).toBe(false);
});

it("nombre, descripción y foto, solo un administrador y solo con una foto suya", async () => {
  const photo = `https://abc.supabase.co/storage/v1/object/public/avatars/${NICO}/group-1.jpg`;
  expect(await value(LUIS, `update_friend_group('${id}', 'Otro', '')`)).toBe(false);
  expect(await value(NICO, `update_friend_group('${id}', 'Gym', 'Los lunes, pierna', '${photo}')`)).toBe(true);
  expect(await value(NICO, `update_friend_group('${id}', 'Gym', '', 'https://malo.com/a.jpg')`)).toBe(false);
  expect(await value(ANA, `update_friend_group('${id}', 'Gym', '', '${photo}')`)).toBe(false);
  expect(await value(ANA, `update_friend_group('${id}', 'Gym', 'Los lunes, pierna')`)).toBe(true);
  expect((await groups(LUIS))[0]).toMatchObject({ name: "Gym", description: "Los lunes, pierna", photo_url: photo });
  expect(await value(ANA, `update_friend_group('${id}', 'Gym', '', '')`)).toBe(true);
  expect((await groups(LUIS))[0]).toMatchObject({ description: "", photo_url: null });
});

it("a quien lo creó no lo sacan; siempre queda un administrador", async () => {
  expect(await value(ANA, `leave_friend_group('${id}', '${NICO}')`)).toBe(false);
  expect(await value(ANA, `set_group_admin('${id}', '${NICO}', false)`)).toBe(false);
  expect(await value(LUIS, `leave_friend_group('${id}', '${ANA}')`)).toBe(false);
  expect(await value(NICO, `set_group_admin('${id}', '${ANA}', false)`)).toBe(true);
  expect(await value(NICO, `set_group_admin('${id}', '${NICO}', false)`)).toBe(false);
  expect(await value(NICO, `leave_friend_group('${id}')`)).toBe(true);
  expect(await admins(LUIS)).toEqual(["Ana"]);
  expect(await value(ANA, `leave_friend_group('${id}', '${LUIS}')`)).toBe(true);
  expect(await groups(ANA)).toMatchObject([{ name: "Gym", mine: true, size: 1 }]);
  expect(await value(ANA, `leave_friend_group('${id}')`)).toBe(true);
  expect((await db.query("SELECT 1 FROM public.friend_groups")).rows).toHaveLength(0);
});

it("si el creador borra su cuenta, el grupo sigue con otro administrador", async () => {
  const other = String(await value(EVA, `create_friend_group('Dúo', ARRAY['${ANA}']::uuid[], 'Hola')`));
  await value(ANA, `answer_group_invite('${other}', true)`);
  await db.exec(`DELETE FROM auth.users WHERE id = '${EVA}'`);
  expect(await groups(ANA)).toMatchObject([{ name: "Dúo", description: "Hola", mine: true, size: 1 }]);
});

it("sin sesión no responde, y las tablas no se leen", async () => {
  await expect(as(null, "SELECT * FROM public.my_friend_groups()")).rejects.toThrow();
  await expect(as(NICO, "SELECT * FROM public.friend_group_members")).rejects.toThrow();
  await expect(as(NICO, `SELECT public.is_group_admin('${id}')`)).rejects.toThrow();
});
