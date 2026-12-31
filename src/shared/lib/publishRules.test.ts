import { expect, it } from "vitest";
import { COMMUNITY_ROUTINES } from "@/shared/lib/communityRoutines";
import { isEmptyName, publishProblems as problemsWith, routineLimits, type RoutineLimits } from "@/shared/lib/publishRules";

/** Los valores de Admin → Reglas a 31-12-2026. */
const ADMIN = routineLimits({ min_sets_per_session: 12, max_sets_per_session: 20, series_p1_min: 3, series_p1_max: 4, series_p2_min: 2, series_p2_max: 3, series_p3_min: 2, series_p3_max: 2, reps_fuerza: "4-6", reps_hipertrofia: "6-12", reps_resistencia: "12-20", rest_fuerza: "180s", rest_hipertrofia: "90s", rest_resistencia: "60s" });
const ANY: RoutineLimits = { sets: [0, 99], series: [0, 99], reps: [0, 99], rest: [0, 999] };
const publishProblems = (name: string, sessions: Parameters<typeof problemsWith>[1]) => problemsWith(name, sessions, ANY);
const ex = (name: string, muscle_group: string, series = 3) => ({ name, muscle_group, series });
const push = [ex("Press banca", "Pecho"), ex("Elevación lateral", "Hombros"), ex("Extensión de tríceps", "Tríceps")];
const pull = [ex("Jalón al pecho", "Espalda"), ex("Remo", "Espalda"), ex("Curl", "Bíceps")];

it("las rutinas de la casa cumplen las reglas", () => {
  for (const routine of COMMUNITY_ROUTINES) for (const limits of [ADMIN, routineLimits()]) expect(problemsWith(routine.name, routine.days, limits), routine.name).toEqual([]);
});
it("las reglas de Admin mandan: series por sesión y por ejercicio, repeticiones y descanso", () => {
  expect(ADMIN).toEqual({ sets: [12, 20], series: [2, 4], reps: [4, 20], rest: [60, 180] });
  const day = (series: number, reps: string, rest: string) => [{ day_title: "Push", exercises: push.map((item) => ({ ...item, series, reps, rest })) }];
  expect(problemsWith("Push", day(4, "8-10", "90s"), ADMIN)).toEqual([]);
  expect(problemsWith("Push", day(3, "8-10", "90s"), ADMIN)).toEqual(["«Push» suma 9 series: entre 12 y 20 por sesión."]);
  const wrong = problemsWith("Push", day(7, "30", "5 min"), ADMIN);
  expect(wrong).toHaveLength(4);
  expect(wrong[1]).toContain("entre 2 y 4 series por ejercicio");
  expect(problemsWith("Push", day(4, "30 s", "2 min"), ADMIN)).toEqual([]);
});
it("un nombre que no dice nada no vale; uno normal, sí", () => {
  for (const name of ["Hola", "Ccc", "asdf", "x", "Mi rutina", "...", "Ojo", "aaaa"]) expect(isEmptyName(name), name).toBe(true);
  for (const name of ["PPL", "Push", "Torso y pierna", "HIIT", "Full body A", "Fuerza 5x5"]) expect(isEmptyName(name), name).toBe(false);
});
it("los ejercicios tienen que encajar con el nombre", () => {
  expect(publishProblems("Push Pull", [{ day_title: "Push", exercises: push }, { day_title: "Pull", exercises: pull }])).toEqual([]);
  expect(publishProblems("Semana dura", [{ day_title: "Push", exercises: pull }])).toEqual(["«Push» no tiene ningún ejercicio de empuje."]);
  expect(publishProblems("Pierna completa", [{ day_title: null, exercises: push }])).toEqual(["«Pierna completa» no tiene ningún ejercicio de pierna."]);
  expect(publishProblems("Semana dura", [{ day_title: "Pecho", exercises: [push[0], ...pull] }])).toEqual(["«Pecho» no encaja: la mayoría de sus ejercicios trabajan otra cosa."]);
});
it("ni sesiones a medias, ni repetidos, ni copias", () => {
  expect(publishProblems("Fuerza (copia)", [{ day_title: "Push", exercises: [push[0], push[0]] }]))
    .toEqual(["Quita «(copia)» del nombre.", "«Push» necesita al menos 3 ejercicios.", "«Push» repite Press banca."]);
});
