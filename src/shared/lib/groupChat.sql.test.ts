// @vitest-environment node
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { afterAll, beforeAll, expect, it } from "vitest";
import { PGlite } from "@electric-sql/pglite";

const sql = (name: string) => readFileSync(resolve(__dirname, `../../../supabase/migrations/${name}`), "utf8");
const [NICO, ANA, LUIS, EVA] = [1, 2, 3, 4].map((n) => `00000000-0000-0000-0000-00000000000${n}`);
const msg = (n: number) => `10000000-0000-0000-0000-0000000000${String(n).padStart(2, "0")}`;
let db: PGlite, group = "";
const as = async (who: string | null, query: string) => {
  await db.exec(`SELECT set_config('request.jwt.claim.sub', '${who ?? ""}', false); SET ROLE ${who ? "authenticated" : "anon"};`);
  try { return (await db.query<Record<string, unknown>>(query)).rows; } finally { await db.exec("RESET ROLE"); }
};
const value = async (who: string, call: string) => (await as(who, `SELECT public.${call} v`))[0].v;
type Chat = { messages: { id: string; name: string; kind: string; body: string; is_me: boolean; cheers: number; cheered: boolean }[]; more: boolean; muted: boolean };
const chat = async (who: string) => await value(who, `group_chat('${group}')`) as Chat;
const notices = async (who: string, type: string) => (await db.query<{ title: string; message: string }>(`SELECT title, message FROM public.notifications WHERE user_id = '${who}' AND type = '${type}'`)).rows;
const say = (who: string, n: number, text: string) => value(who, `send_group_message('${group}', '${msg(n)}', '${text}')`);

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
    CREATE TABLE public.profiles (user_id uuid PRIMARY KEY, name text, name_public boolean, avatar_public boolean, avatar_url text);
    CREATE FUNCTION public.has_active_nutrition_access(_u uuid) RETURNS boolean LANGUAGE sql STABLE AS $$ SELECT false $$;
    CREATE FUNCTION public.get_free_campaign() RETURNS boolean LANGUAGE sql STABLE AS $$ SELECT false $$;
    CREATE TABLE public.day_completions (user_id uuid, day_label text, completed_at date);
    GRANT ALL ON public.day_completions TO authenticated;
    CREATE TABLE public.training_plan (user_id uuid, workouts_json jsonb, routines_json jsonb);
    CREATE TABLE public.notifications (user_id uuid, type text, title text, message text, read boolean NOT NULL DEFAULT false, created_at timestamptz DEFAULT now());
    CREATE TABLE public.routine_templates (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), name text, description text, days jsonb, cover_url text, is_public boolean DEFAULT false);
    INSERT INTO auth.users VALUES ('${NICO}'), ('${ANA}'), ('${LUIS}'), ('${EVA}');
    INSERT INTO public.user_roles VALUES ('${EVA}', 'admin');
    INSERT INTO public.profiles VALUES ('${NICO}', 'Nico San', true, true, null), ('${ANA}', 'Ana Ruiz', true, true, null), ('${LUIS}', 'Luis Gil', false, false, null), ('${EVA}', 'Eva', true, true, null);
    INSERT INTO public.training_plan VALUES ('${ANA}', '[{"day": "Lunes", "day_title": "Push"}]', '[]'), ('${NICO}', '[{"day": "Jueves", "type": "gimnasio", "routine_name": "Full Body A · Pecho y espalda"}]', '[]');
  `);
  for (const file of ["20261228170000_friends.sql", "20261229130000_friend_ranking.sql", "20261229213000_friend_muscle_levels.sql", "20261231100000_community_authors.sql", "20261231120000_share_routines.sql", "20261231200000_user_feedback.sql",
    "20261231210000_usernames.sql", "20261231220000_routine_links.sql", "20261231230000_friend_groups.sql", "20261231233000_group_muscle_levels.sql", "20261231234000_group_admins.sql", "20261231235000_group_social.sql", "20261231236000_friend_showcase.sql",
    "20261231237000_social_plus.sql", "20270101150000_group_chat.sql", "20270101150000_group_chat.sql"]) await db.exec(sql(file));
  await db.exec(`INSERT INTO public.friendships VALUES ('${NICO}', '${ANA}'), ('${NICO}', '${LUIS}'), ('${NICO}', '${EVA}');`);
  for (const who of [NICO, ANA, LUIS, EVA]) await value(who, "my_username()");
  group = String(await value(NICO, `create_friend_group('Gym', ARRAY['${ANA}','${LUIS}']::uuid[])`));
  for (const who of [ANA, LUIS]) await value(who, `answer_group_invite('${group}', true)`);
}, 60_000);
afterAll(() => db.close());

it("se escribe y se lee solo dentro del grupo; reintentar no repite y hay un solo aviso sin leer", async () => {
  expect(await say(NICO, 1, "  Hoy a las 7  ")).toBe("sent");
  expect(await say(NICO, 1, "Hoy a las 7")).toBe("sent");
  expect(await say(NICO, 2, "¿Quién viene?")).toBe("sent");
  expect(await say(EVA, 3, "hola")).toBe("missing");
  expect(await say(ANA, 4, "   ")).toBe("missing");
  expect(await notices(ANA, "group_message")).toEqual([{ title: "«Gym»", message: "Nico: ¿Quién viene?" }]);
  expect(await notices(NICO, "group_message")).toEqual([]);
  expect(await as(ANA, "SELECT unread, last_name, last_body FROM public.my_group_chats()")).toEqual([{ unread: 2, last_name: "Nico", last_body: "¿Quién viene?" }]);
  expect((await chat(ANA)).messages.map((m) => [m.name, m.body, m.is_me])).toEqual([["Nico", "Hoy a las 7", false], ["Nico", "¿Quién viene?", false]]);
  expect(await notices(ANA, "group_message")).toEqual([]);
  expect((await as(ANA, "SELECT unread FROM public.my_group_chats()"))[0].unread).toBe(0);
  expect(await value(EVA, `group_chat('${group}')`)).toBeNull();
  await expect(as(ANA, "SELECT * FROM public.group_messages")).rejects.toThrow();
  await expect(as(null, `SELECT public.group_chat('${group}')`)).rejects.toThrow();
});

it("al entrenar se publica solo, una vez al día y con el nombre de la sesión; se puede animar y apagar", async () => {
  await as(ANA, `INSERT INTO public.day_completions VALUES ('${ANA}', 'Lunes', current_date), ('${ANA}', 'Mi PPL · Pull', current_date)`);
  await as(ANA, `INSERT INTO public.day_completions VALUES ('${ANA}', 'Lunes', current_date - 30)`);
  const post = (await chat(NICO)).messages.filter((m) => m.kind === "workout");
  expect(post).toMatchObject([{ name: "Ana", body: "Push", cheers: 0 }]);
  expect(await value(NICO, `cheer_workout('${post[0].id}')`)).toBe(true);
  await value(NICO, `cheer_workout('${post[0].id}', false)`);
  await value(NICO, `cheer_workout('${post[0].id}')`);
  expect(await notices(ANA, "group_cheer")).toEqual([{ title: "Nico te anima", message: "Ha visto que has entrenado. Sigue así." }]);
  expect(await value(ANA, `cheer_workout('${post[0].id}')`)).toBe(false);
  expect(await value(EVA, `cheer_workout('${post[0].id}')`)).toBe(false);
  expect((await chat(NICO)).messages.slice(-1)[0]).toMatchObject({ cheers: 1, cheered: true });
  // Una app de antes guarda solo los otros dos interruptores.
  await as(LUIS, "SELECT public.set_my_showcase(p_medals => false, p_routines => false, p_workouts => false)");
  await as(LUIS, "SELECT public.set_my_showcase(p_medals => true, p_routines => false)");
  expect(await as(LUIS, "SELECT * FROM public.my_showcase()")).toEqual([{ medals_public: true, routines_public: false, workouts_public: false }]);
  await as(LUIS, `INSERT INTO public.day_completions VALUES ('${LUIS}', 'Jueves', current_date)`);
  await as(NICO, `INSERT INTO public.day_completions VALUES ('${NICO}', 'Jueves', current_date)`);
  expect((await chat(ANA)).messages.filter((m) => m.kind === "workout").map((m) => [m.name, m.body])).toEqual([["Ana", "Push"], ["Nico", "Full Body A"]]);
});

it("silenciar quita los avisos, los insultos se tapan y escribir sin parar tiene un tope", async () => {
  expect(await value(ANA, `mute_group('${group}', true)`)).toBe(true);
  await say(NICO, 5, "Menuda zorra de serie");
  expect(await notices(ANA, "group_message")).toEqual([]);
  expect((await chat(ANA)).messages.slice(-1)[0]?.body).toBe("Menuda *** de serie");
  expect((await chat(ANA)).muted).toBe(true);
  for (let n = 10; n < 30; n++) await say(LUIS, n, `mensaje ${n}`);
  expect(await say(LUIS, 31, "uno más")).toBe("limit");
});

it("borra quien lo escribe, quien administra el grupo y Admin; lo denunciado llega con el texto", async () => {
  expect(await value(ANA, `delete_group_message('${msg(1)}')`)).toBe(false);
  expect(await value(NICO, `delete_group_message('${msg(10)}')`)).toBe(true);
  expect(await value(LUIS, `delete_group_message('${msg(11)}')`)).toBe(true);
  expect(await value(ANA, `report_abuse('offensive', 'no mola', NULL, NULL, '${msg(12)}')`)).toBe(true);
  expect(await value(EVA, `report_abuse('offensive', '', NULL, NULL, '${msg(12)}')`)).toBe(false);
  const [row] = (await db.query<{ message: string; chat_message: string }>("SELECT message, chat_message FROM public.user_feedback")).rows;
  expect(row.message).toContain("Mensaje: «mensaje 12»");
  expect(row.message).toContain("no mola");
  expect(row.chat_message).toBe(msg(12));
  expect(await value(EVA, `delete_group_message('${msg(12)}')`)).toBe(true);
  // La forma de antes, sin mensaje, sigue valiendo.
  expect(await value(ANA, `report_abuse(p_reason => 'other', p_message => '', p_user => '${LUIS}', p_group => '${group}')`)).toBe(true);
});

it("con alguien bloqueado no os leéis ni llegan avisos, y quien entra nuevo no ve lo de antes", async () => {
  await value(ANA, `mute_group('${group}', false)`);
  await value(ANA, `block_user('${LUIS}')`);
  expect((await chat(ANA)).messages.some((m) => m.name === "@luis")).toBe(false);
  await value(NICO, `invite_to_group('${group}', ARRAY['${EVA}']::uuid[])`);
  await value(EVA, `answer_group_invite('${group}', true)`);
  expect((await chat(EVA)).messages).toEqual([]);
  await say(NICO, 40, "Bienvenida");
  expect((await chat(EVA)).messages.map((m) => m.body)).toEqual(["Bienvenida"]);
  await value(EVA, `leave_friend_group('${group}')`);
  expect(await value(EVA, `group_chat('${group}')`)).toBeNull();
});
