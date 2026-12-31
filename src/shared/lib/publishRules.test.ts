import { expect, it } from "vitest";
import { COMMUNITY_ROUTINES } from "@/shared/lib/communityRoutines";
import { isEmptyName, publishProblems } from "@/shared/lib/publishRules";

const ex = (name: string, muscle_group: string, series = 3) => ({ name, muscle_group, series });
const push = [ex("Press banca", "Pecho"), ex("Elevación lateral", "Hombros"), ex("Extensión de tríceps", "Tríceps")];
const pull = [ex("Jalón al pecho", "Espalda"), ex("Remo", "Espalda"), ex("Curl", "Bíceps")];

it("las rutinas de la casa cumplen las reglas", () => {
  for (const routine of COMMUNITY_ROUTINES) expect(publishProblems(routine.name, routine.days), routine.name).toEqual([]);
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
