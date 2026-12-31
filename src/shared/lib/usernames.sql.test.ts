// @vitest-environment node
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { afterAll, beforeAll, expect, it } from "vitest";
import { PGlite } from "@electric-sql/pglite";

const sql = (name: string) => readFileSync(resolve(__dirname, `../../../supabase/migrations/${name}`), "utf8");
const [NICO, NICO2, ANA] = [1, 2, 3].map((n) => `00000000-0000-0000-0000-00000000000${n}`);
let db: PGlite;
const as = async (who: string, query: string) => {
  await db.exec(`SELECT set_config('request.jwt.claim.sub', '${who}', false); SET ROLE authenticated;`);
  try { return (await db.query<Record<string, unknown>>(query)).rows; } finally { await db.exec("RESET ROLE"); }
};
const value = async (who: string, call: string) => (await as(who, `SELECT public.${call} v`))[0].v;

beforeAll(async () => {
  db = new PGlite();
  await db.exec(`
    CREATE ROLE anon; CREATE ROLE authenticated; CREATE SCHEMA auth;
    CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
    GRANT USAGE ON SCHEMA auth TO authenticated;
    CREATE TABLE auth.users (id uuid PRIMARY KEY);
    CREATE TYPE public.app_role AS ENUM ('admin', 'user');
    CREATE FUNCTION public.has_role(_u uuid, _r public.app_role) RETURNS boolean LANGUAGE sql STABLE AS $$ SELECT false $$;
    CREATE TABLE public.profiles (user_id uuid PRIMARY KEY, name text, name_public boolean, avatar_public boolean, avatar_url text);
    CREATE TABLE public.day_completions (user_id uuid, completed_at date);
    CREATE TABLE public.notifications (user_id uuid, type text, title text, message text);
    INSERT INTO auth.users VALUES ('${NICO}'), ('${NICO2}'), ('${ANA}');
    INSERT INTO public.profiles VALUES ('${NICO}', 'Nicolás San', true, true, 'n.png'), ('${NICO2}', 'Nicolas', false, false, 'x.png'), ('${ANA}', 'Al', true, false, 'a.png');
  `);
  await db.exec(sql("20261228170000_friends.sql"));
  await db.exec(sql("20261231210000_usernames.sql"));
}, 60_000);
afterAll(() => db.close());

it("cada cuenta nace con su nombre, sin repetir, y se puede cambiar", async () => {
  expect(await value(NICO, "my_username()")).toBe("nicolas");
  expect(await value(NICO2, "my_username()")).toBe("nicolas2");
  expect(await value(ANA, "my_username()")).toBe("atleta");
  expect(await value(NICO, "my_username()")).toBe("nicolas");
  expect(await value(ANA, "set_username(' Ana_R ')")).toBe("ok");
  expect(await value(ANA, "set_username('nicolas')")).toBe("taken");
  expect(await value(ANA, "set_username('admin')")).toBe("taken");
  expect(await value(ANA, "set_username('a b')")).toBe("invalid");
  expect(await value(ANA, "my_username()")).toBe("ana_r");
  await expect(as(ANA, "SELECT * FROM public.usernames")).rejects.toThrow();
});

it("se pide, se acepta y sois amigos; un no no se repite ni se cuenta", async () => {
  expect(await value(NICO, "request_friend('ANA_R')")).toBe("sent");
  expect(await value(NICO, "request_friend('nadie')")).toBe("missing");
  expect(await value(NICO, "request_friend('nicolas')")).toBe("self");
  expect(await as(ANA, "SELECT username, name, avatar_url FROM public.my_friend_requests()")).toEqual([{ username: "nicolas", name: "Nicolás San", avatar_url: "n.png" }]);
  expect(await value(NICO, `answer_friend_request('${ANA}', true)`)).toBe(false);
  expect(await value(ANA, `answer_friend_request('${NICO}', false)`)).toBe(true);
  expect(await value(NICO, "request_friend('ana_r')")).toBe("sent");
  expect(await as(ANA, "SELECT * FROM public.my_friend_requests()")).toHaveLength(0);
  expect((await db.query("SELECT 1 FROM public.notifications WHERE type = 'friend_request'")).rows).toHaveLength(1);
  // Si luego es ella quien lo pide, ya está: los dos quieren.
  expect(await value(ANA, "request_friend('nicolas')")).toBe("added");
  expect(await value(NICO, "request_friend('ana_r')")).toBe("friends");
  expect((await db.query("SELECT 1 FROM public.friend_requests")).rows).toHaveLength(0);
  // Sin nombre público, solo su usuario.
  expect(await value(NICO2, "request_friend('ana_r')")).toBe("sent");
  expect(await as(ANA, "SELECT username, name, avatar_url FROM public.my_friend_requests()")).toEqual([{ username: "nicolas2", name: null, avatar_url: null }]);
  expect(await value(ANA, `answer_friend_request('${NICO2}', true)`)).toBe(true);
  expect((await db.query("SELECT 1 FROM public.friendships")).rows).toHaveLength(2);
});
