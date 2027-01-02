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
type Chat = { messages: { id: string; name: string; kind: string; body: string; is_me: boolean; cheers: number; cheered: boolean; ratio: number | null; routine: { author: string; days: { exercises: unknown[] }[] } | null }[]; more: boolean; muted: boolean };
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
    CREATE FUNCTION public.has_active_nutrition_access(_u uuid) RETURNS boolean LANGUAGE sql STABLE AS $$ SELECT _u <> '${LUIS}' $$;
    CREATE FUNCTION public.get_free_campaign() RETURNS boolean LANGUAGE sql STABLE AS $$ SELECT false $$;
    CREATE TABLE public.day_completions (user_id uuid, day_label text, completed_at date);
    GRANT ALL ON public.day_completions TO authenticated;
    CREATE TABLE public.training_plan (user_id uuid, workouts_json jsonb, routines_json jsonb);
    CREATE TABLE public.notifications (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_id uuid, type text, title text, message text, read boolean NOT NULL DEFAULT false, created_at timestamptz DEFAULT now());
    CREATE TABLE public.routine_templates (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), name text, description text, days jsonb, cover_url text, is_public boolean DEFAULT false);
    INSERT INTO auth.users VALUES ('${NICO}'), ('${ANA}'), ('${LUIS}'), ('${EVA}');
    INSERT INTO public.user_roles VALUES ('${EVA}', 'admin');
    INSERT INTO public.profiles VALUES ('${NICO}', 'Nico San', true, true, null), ('${ANA}', 'Ana Ruiz', true, true, null), ('${LUIS}', 'Luis Gil', false, false, null), ('${EVA}', 'Eva', true, true, null);
    INSERT INTO public.training_plan VALUES ('${ANA}', '[{"day": "Lunes", "day_title": "Push"}]', '[]'), ('${NICO}', '[{"day": "Jueves", "type": "gimnasio", "routine_name": "Full Body A · Pecho y espalda"}]', '[]');
  `);
  for (const file of ["20261228170000_friends.sql", "20261229130000_friend_ranking.sql", "20261229213000_friend_muscle_levels.sql", "20261231100000_community_authors.sql", "20261231120000_share_routines.sql", "20261231200000_user_feedback.sql",
    "20261231210000_usernames.sql", "20261231220000_routine_links.sql", "20261231230000_friend_groups.sql", "20261231233000_group_muscle_levels.sql", "20261231234000_group_admins.sql", "20261231235000_group_social.sql", "20261231236000_friend_showcase.sql",
    "20261231237000_social_plus.sql", "20270101150000_group_chat.sql", "20270101200000_group_sharing.sql", "20270101200000_group_sharing.sql", "20270101190000_friend_notice_texts.sql", "20270102040000_group_delete_for_all.sql", "20270102040000_group_delete_for_all.sql", "20270102050000_routine_shared_by.sql", "20270102050000_routine_shared_by.sql", "20270102060000_group_carousel.sql", "20270102060000_group_carousel.sql"]) await db.exec(sql(file));
  await db.exec(`INSERT INTO public.friendships VALUES ('${NICO}', '${ANA}'), ('${NICO}', '${LUIS}'), ('${NICO}', '${EVA}');`);
  for (const who of [NICO, ANA, LUIS, EVA]) await value(who, "my_username()");
  group = String(await value(NICO, `create_friend_group('Gym', ARRAY['${ANA}','${LUIS}']::uuid[])`));
  for (const who of [ANA, LUIS]) await value(who, `answer_group_invite('${group}', true)`);
}, 60_000);
afterAll(() => db.close());

const JPEG = "/9j/4AAQSkZJRg==";
const days = (custom: boolean, name = "Press banca") => JSON.stringify([{ day: "Lunes", type: "gimnasio", day_title: "Push", ...(custom && { custom: true }), exercises: [name, "Fondos", "Aperturas"].map((n) => ({ exercise_id: n, name: n, series: 3, reps: "10", weight: "80", rest: "90s" })) }]);

it("una imagen la ve solo quien ve el mensaje y se borra con él", async () => {
  expect(await value(ANA, `send_group_image('${group}', '${msg(40)}', '${JPEG}', 0.8)`)).toBe("sent");
  expect(await value(ANA, `send_group_image('${group}', '${msg(40)}', '${JPEG}', 0.8)`)).toBe("sent");
  expect(await value(ANA, `send_group_image('${group}', '${msg(41)}', 'iVBORw0KGgo=', 0.8)`)).toBe("invalid");
  expect(await value(EVA, `send_group_image('${group}', '${msg(41)}', '${JPEG}', 0.8)`)).toBe("missing");
  expect((await chat(NICO)).messages).toMatchObject([{ kind: "image", body: "Imagen", ratio: 0.8 }]);
  expect(await value(NICO, `group_image('${msg(40)}')`)).toBe(JPEG);
  expect(await value(EVA, `group_image('${msg(40)}')`)).toBeNull();
  expect(await notices(LUIS, "group_message")).toEqual([{ title: "«Gym»", message: "Ana ha enviado una imagen" }]);
  // Denunciada, la ve quien administra la app.
  await value(NICO, `report_abuse('offensive', '', NULL, NULL, '${msg(40)}')`);
  expect(await value(EVA, `group_image('${msg(40)}')`)).toBe(JPEG);
  await expect(as(NICO, "SELECT * FROM public.group_message_images")).rejects.toThrow();
  await value(ANA, `delete_group_message('${msg(40)}')`);
  expect((await db.query("SELECT * FROM public.group_message_images")).rows).toEqual([]);
  // Sin rastro: tampoco queda el aviso de que la envió.
  expect(await notices(LUIS, "group_message")).toEqual([]);
});

it("un entreno entero es un mensaje con varias imágenes", async () => {
  const send = (who: string, n: number, images: string[]) => value(who, `send_group_images('${group}', '${msg(n)}', ARRAY[${images.map((i) => `'${i}'`).join(",")}]::text[], 0.8)`);
  for (let i = 0; i < 2; i++) expect(await send(ANA, 44, [JPEG, "/9j/BBBB", "/9j/CCCC"])).toBe("sent");
  expect(await send(ANA, 45, [JPEG, "mal"])).toBe("invalid");
  expect(await send(ANA, 45, [])).toBe("invalid");
  expect(await send(EVA, 45, [JPEG])).toBe("missing");
  expect((await chat(NICO)).messages).toMatchObject([{ kind: "image", body: "Imágenes", pages: 3 }]);
  expect(await value(NICO, `group_image('${msg(44)}')`)).toBe(JPEG);
  expect(await value(NICO, `group_image('${msg(44)}', 2)`)).toBe("/9j/CCCC");
  expect(await value(EVA, `group_image('${msg(44)}', 1)`)).toBeNull();
  expect(await notices(LUIS, "group_message")).toEqual([{ title: "«Gym»", message: "Ana ha enviado imágenes" }]);
  await say(ANA, 46, "hola");
  await value(ANA, `delete_group_message('${msg(46)}')`);
  expect(await notices(LUIS, "group_message")).toEqual([{ title: "«Gym»", message: "Ana ha enviado imágenes" }]);
  await value(ANA, `delete_group_message('${msg(44)}')`);
  expect((await db.query("SELECT * FROM public.group_message_images")).rows).toEqual([]);
  expect(await notices(LUIS, "group_message")).toEqual([]);
});

it("eliminar para todos no deja rastro en los avisos", async () => {
  await say(ANA, 42, "hola");
  await say(ANA, 43, "un secreto");
  await value(ANA, `delete_group_message('${msg(43)}')`);
  expect(await notices(LUIS, "group_message")).toEqual([{ title: "«Gym»", message: "Ana: hola" }]);
  expect(JSON.stringify((await db.query("SELECT * FROM public.notifications")).rows)).not.toContain("secreto");
  // De lo ya cargado, solo queda lo que sigue; a quien no está dentro no se le dice nada.
  const left = (who: string) => value(who, `group_messages_left(ARRAY['${msg(42)}','${msg(43)}']::uuid[])`);
  expect(await left(LUIS)).toEqual([msg(42)]);
  expect(await left(EVA)).toEqual([]);
  // Un aviso ya leído también se va, y con el último mensaje, el que quedaba sin leer.
  await db.exec(`UPDATE public.notifications SET read = true WHERE user_id = '${NICO}' AND type = 'group_message'`);
  await value(ANA, `delete_group_message('${msg(42)}')`);
  for (const who of [NICO, LUIS]) expect(await notices(who, "group_message")).toEqual([]);
  await expect(as(null, `SELECT public.group_messages_left('{}')`)).rejects.toThrow();
});

it("la rutina guardada del chat dice quién la compartió, también entre amigos", async () => {
  const mine = (who: string) => as(who, "SELECT routine_key, friend_name, accepted, received FROM public.my_routine_friends()");
  await value(ANA, `share_routine_with_group('${group}', 'La de Ana', '${days(true, "Jalón al pecho")}')`);
  const { id } = (await chat(LUIS)).messages.find((m) => m.body === "La de Ana")!;
  expect(await value(ANA, `keep_group_routine('${id}', 'x')`)).toBe(false);
  expect(await value(EVA, `keep_group_routine('${id}', 'x')`)).toBe(false);
  // Luis y Ana no son amigos: basta con el grupo.
  for (const key of ["vieja", "de-luis"]) expect(await value(LUIS, `keep_group_routine('${id}', '${key}')`)).toBe(true);
  expect(await mine(LUIS)).toEqual([{ routine_key: "de-luis", friend_name: "Ana", accepted: true, received: true }]);
  expect(await mine(ANA)).toEqual([]);
  // Directa entre amigos: quien la recibe ve de quién es; quien la pasó, con quién la tiene.
  await as(NICO, `SELECT public.share_routine('${ANA}', 'Pierna', '${days(true, "Prensa")}', NULL, 'de-nico')`);
  const [share] = await as(ANA, "SELECT id FROM public.my_shared_routines()");
  await as(ANA, `SELECT public.accept_shared_routine('${share.id}', 'de-ana')`);
  expect(await mine(ANA)).toEqual([{ routine_key: "de-ana", friend_name: "Nico", accepted: true, received: true }]);
  expect(await mine(NICO)).toEqual([{ routine_key: "de-nico", friend_name: "Ana", accepted: true, received: false }]);
  await as(LUIS, "SELECT public.leave_shared_routine('de-luis')");
  expect(await mine(LUIS)).toEqual([]);
  await db.exec("DELETE FROM public.group_messages");
});

it("una rutina sale en el chat con su autor, sin kilos, y se guarda de un toque", async () => {
  await db.exec(`INSERT INTO public.routine_templates (name, days, is_public) VALUES ('La nuestra', '${days(true, "Sentadilla")}', true)`);
  const send = (who: string, json: string) => value(who, `share_routine_with_group('${group}', 'Mi PPL', '${json}')`);
  expect(await send(ANA, days(true))).toBe(2);
  await send(ANA, days(true, "Sentadilla"));
  await send(NICO, days(false, "Remo"));
  await send(NICO, days(true));
  const sent = (await chat(LUIS)).messages.filter((m) => m.kind === "routine");
  expect(sent.map((m) => m.routine?.author)).toEqual(["Ana", "Autopilot", "Autopilot", "Ana"]);
  expect(sent[0].routine?.days[0].exercises).toHaveLength(2);
  const saved = await value(LUIS, `save_group_routine('${sent[0].id}')`) as { name: string; author: string; days: { exercises: { weight: string }[] }[] };
  expect([saved.name, saved.author, saved.days[0].exercises.length, saved.days[0].exercises[0].weight]).toEqual(["Mi PPL", "Ana", 3, "0"]);
  await value(LUIS, `save_group_routine('${sent[0].id}')`);
  expect((await chat(LUIS)).messages.find((m) => m.id === sent[0].id)).toMatchObject({ cheers: 1, cheered: true });
  expect(await notices(ANA, "group_cheer")).toHaveLength(1);
  expect(await value(EVA, `save_group_routine('${sent[0].id}')`)).toBeNull();
  await expect(send(EVA, days(true))).rejects.toThrow();
});

it("una medalla nueva sale en el grupo, con su nombre solo si las enseñas, y el ranking las cuenta", async () => {
  const medals = async () => (await chat(NICO)).messages.filter((m) => m.kind === "medal").map((m) => [m.name, m.body]);
  await as(ANA, `SELECT public.set_my_medals('["s1", "s2"]')`);
  expect(await medals()).toEqual([]);
  await as(ANA, `SELECT public.set_my_medals('["s1", "s3"]')`);
  await as(ANA, "SELECT public.set_my_showcase(true, false)");
  await as(ANA, `SELECT public.set_my_medals('["s4"]')`);
  await as(ANA, `SELECT public.set_my_medals('["s4"]')`);
  expect(await medals()).toEqual([["Ana", ""], ["Ana", "s4"]]);
  const [first] = (await chat(NICO)).messages.filter((m) => m.kind === "medal");
  expect(await value(NICO, `cheer_workout('${first.id}')`)).toBe(true);
  await as(ANA, `SELECT public.set_my_muscle_levels('{"Pecho": 2, "Espalda": 0}')`);
  const board = await value(NICO, `social_ranking('${group}')`) as { rows: { user_id: string; medals: number; muscles: number }[] };
  expect(board.rows.find((r) => r.user_id === ANA)).toMatchObject({ medals: 4, muscles: 4 });
  expect(board.rows.find((r) => r.user_id === NICO)).toMatchObject({ medals: 0, muscles: 0 });
  expect(await value(LUIS, `social_ranking('${group}')`)).toEqual({ plus: false, rows: [] });
});

it("los avisos de amistad dicen dónde se acepta", async () => {
  await value(LUIS, `request_friend('${(await value(ANA, "my_username()"))}')`);
  expect((await notices(ANA, "friend_request")).map((n) => n.message)).toEqual(["Acéptalo en Amigos, arriba."]);
});
