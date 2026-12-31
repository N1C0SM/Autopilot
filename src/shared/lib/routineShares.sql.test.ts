// @vitest-environment node
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { afterAll, beforeAll, expect, it } from "vitest";
import { PGlite } from "@electric-sql/pglite";

const sql = (name: string) => readFileSync(resolve(__dirname, `../../../supabase/migrations/${name}`), "utf8");
const [ME, ANA, OTHER] = [1, 2, 3].map((n) => `00000000-0000-0000-0000-00000000000${n}`);
let db: PGlite;

beforeAll(async () => {
  db = new PGlite();
  await db.exec(`
    CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role; CREATE SCHEMA auth;
    CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
    GRANT USAGE ON SCHEMA auth TO authenticated, anon;
    CREATE TABLE auth.users (id uuid PRIMARY KEY);
    CREATE TYPE public.app_role AS ENUM ('admin', 'user');
    CREATE FUNCTION public.has_role(_u uuid, _r public.app_role) RETURNS boolean LANGUAGE sql STABLE AS $$ SELECT _u = '${ME}'::uuid $$;
    CREATE TABLE public.profiles (user_id uuid PRIMARY KEY, name text, name_public boolean);
    CREATE TABLE public.day_completions (user_id uuid, completed_at date);
    CREATE TABLE public.routine_templates (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), name text, description text, days jsonb, cover_url text, is_public boolean DEFAULT false);
    INSERT INTO auth.users VALUES ('${ME}'), ('${ANA}'), ('${OTHER}');
    INSERT INTO public.profiles VALUES ('${ME}', 'Nico Pérez', true), ('${ANA}', 'Ana Ruiz', true), ('${OTHER}', 'Eva', true);
  `);
  for (const file of ["20261228170000_friends.sql", "20261231100000_community_authors.sql", "20261231120000_share_routines.sql"]) await db.exec(sql(file));
  await db.exec(`INSERT INTO public.friendships VALUES ('${ME}', '${ANA}')`);
});
afterAll(() => db.close());

const as = async <T,>(user: string, query: string, params: unknown[] = []) => {
  await db.exec("RESET ROLE");
  await db.query("SELECT set_config('request.jwt.claim.sub', $1, false)", [user]);
  await db.exec("SET ROLE authenticated");
  return (await db.query<T>(query, params)).rows;
};
const day = (d: string, name: string, weight = "80") => ({ day: d, day_title: "Push", exercises: [{ name, series: 3, reps: "10", weight, set_targets: [{ weight: "90" }] }] });
const share = (from: string, to: string, days: unknown) => as(from, "SELECT public.share_routine($1, 'PPL', $2)", [to, JSON.stringify(days)]);

it("pasa la rutina a un amigo, sin los kilos, una sola vez, y desaparece al guardarla", async () => {
  await share(ME, ANA, [day("Lunes", "Press banca")]);
  await share(ME, ANA, [day("Martes", "Press banca", "100")]);
  const got = await as<{ id: string; from_name: string; name: string; days: { exercises: Record<string, unknown>[] }[] }>(ANA, "SELECT * FROM public.my_shared_routines()");
  expect(got).toHaveLength(1);
  expect(got[0]).toMatchObject({ from_name: "Nico", name: "PPL" });
  expect(got[0].days[0].exercises[0]).toMatchObject({ name: "Press banca", series: 3, reps: "10", weight: "0" });
  expect(JSON.stringify(got[0].days)).not.toMatch(/80|"90"|100/);
  // Solo quien la recibe la quita.
  await as(OTHER, "SELECT public.dismiss_shared_routine($1)", [got[0].id]);
  expect(await as(ANA, "SELECT * FROM public.my_shared_routines()")).toHaveLength(1);
  await as(ANA, "SELECT public.dismiss_shared_routine($1)", [got[0].id]);
  expect(await as(ANA, "SELECT * FROM public.my_shared_routines()")).toHaveLength(0);
});

it("al guardarla es de los dos: cada uno ve al otro con su clave, y al borrarla deja de serlo", async () => {
  const friends = (user: string) => as<{ routine_key: string; friend_name: string; accepted: boolean }>(user, "SELECT routine_key, friend_name, accepted FROM public.my_routine_friends()");
  await as(ME, "SELECT public.share_routine(_friend => $1, _name => 'Pierna', _days => $2, _source => 'mia')", [ANA, JSON.stringify([day("Lunes", "Prensa")])]);
  expect(await friends(ME)).toEqual([{ routine_key: "mia", friend_name: "Ana", accepted: false }]);
  expect(await friends(ANA)).toEqual([]);
  const [{ id }] = await as<{ id: string }>(ANA, "SELECT id FROM public.my_shared_routines()");
  await as(OTHER, "SELECT public.accept_shared_routine($1, 'x')", [id]);
  expect(await as(ANA, "SELECT id FROM public.my_shared_routines()")).toHaveLength(1);
  await as(ANA, "SELECT public.accept_shared_routine($1, 'suya')", [id]);
  expect(await as(ANA, "SELECT id FROM public.my_shared_routines()")).toHaveLength(0);
  expect(await friends(ME)).toEqual([{ routine_key: "mia", friend_name: "Ana", accepted: true }]);
  expect(await friends(ANA)).toEqual([{ routine_key: "suya", friend_name: "Nico", accepted: true }]);
  await as(ANA, "SELECT public.leave_shared_routine('suya')");
  expect(await friends(ME)).toEqual([]);
});

it("no deja pasarla a quien no es tu amigo ni leer la tabla", async () => {
  await expect(share(ME, OTHER, [day("Lunes", "Press banca")])).rejects.toThrow("not_friends");
  await expect(as(ANA, "SELECT * FROM public.routine_shares")).rejects.toThrow();
});

it("en la Comunidad no entra otra igual, aunque cambien el nombre, los días o los kilos; ponerla al día sí", async () => {
  const publish = (user: string, source: string, name: string, days: unknown) => as(user, "SELECT public.publish_routine($1, $2, $3)", [source, name, JSON.stringify(days)]);
  await publish(ME, "a", "Mi PPL", [day("Lunes", "Press banca"), day("Martes", "Remo")]);
  await publish(ME, "a", "Mi PPL 2", [day("Lunes", "Press banca"), day("Martes", "Remo")]);
  await expect(publish(ANA, "b", "Otra", [day("Jueves", "remo", "5"), day("Viernes", "Press banca")])).rejects.toThrow("duplicate_routine:Mi PPL 2");
  await publish(ANA, "b", "Otra", [day("Jueves", "Remo"), day("Viernes", "Sentadilla")]);
});

it("por enlace, la recibe cualquiera aunque no seáis amigos: sin kilos, el mismo enlace para la misma rutina y solo si existe", async () => {
  await db.exec("RESET ROLE"); await db.exec(sql("20261231220000_routine_links.sql"));
  const make = async (days: unknown) => (await as<{ c: string }>(ME, "SELECT public.create_routine_link('Mi PPL', $1) AS c", [JSON.stringify(days)]))[0].c;
  const code = await make([day("Lunes", "Remo")]);
  expect(code).toMatch(/^[0-9A-F]{12}$/);
  expect(await make([day("Martes", "Remo", "120")])).toBe(code);
  const claim = async (who: string, c = code) => (await as<{ r: string }>(who, "SELECT public.claim_routine_link($1) AS r", [c]))[0].r;
  expect(await claim(ME)).toBe("mine");
  expect(await claim(OTHER, "000000000000")).toBe("missing");
  expect(await claim(OTHER, code.toLowerCase())).toBe("added");
  expect(await claim(OTHER)).toBe("added");
  const got = await as<{ id: string; from_name: string; days: { exercises: Record<string, unknown>[] }[] }>(OTHER, "SELECT * FROM public.my_shared_routines()");
  expect(got).toHaveLength(1);
  expect(got[0].from_name).toBe("Nico");
  expect(got[0].days[0].exercises[0]).toMatchObject({ name: "Remo", weight: "0" });
  expect(JSON.stringify(got[0].days)).not.toMatch(/set_targets|120/);
  await as(OTHER, "SELECT public.accept_shared_routine($1, 'x')", [got[0].id]);
  expect(await claim(OTHER)).toBe("have");
  // Sin amistad no aparece «Con Nico».
  expect(await as(OTHER, "SELECT * FROM public.my_routine_friends()")).toHaveLength(0);
  // La página se ve sin cuenta; crear y recibir, no.
  await db.exec("RESET ROLE; SELECT set_config('request.jwt.claim.sub', '', false); SET ROLE anon");
  expect((await db.query("SELECT * FROM public.get_routine_link($1)", [code])).rows).toMatchObject([{ from_name: "Nico", name: "Mi PPL" }]);
  await expect(db.query("SELECT public.claim_routine_link($1)", [code])).rejects.toThrow();
  await expect(db.query("SELECT * FROM public.routine_links")).rejects.toThrow();
});
