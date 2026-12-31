import { expect, it } from "vitest";
import { groupMuscles, groupMusclesLine } from "@/shared/lib/groupMuscles";

const people = [["n", "Nico", true], ["a", "Ana", false], ["l", "Luis", false]].map(([user_id, name, is_me]) => ({ user_id, name, is_me }) as { user_id: string; name: string; is_me: boolean });
const list = groupMuscles(people, { n: { Pecho: 3, Bíceps: 1, Espalda: 2 }, a: { Pecho: 1, Bíceps: 4, Espalda: 2, Glúteo: 0 }, l: { Pecho: 0, Bíceps: 2 } });
const of = (name: string) => list.find((m) => m.name === name)!;

it("dice quién manda en cada músculo y en qué puesto vas", () => {
  expect(of("Pecho").text).toBe("Mandas tú");
  expect(of("Bíceps").text).toBe("Manda Ana. Vas 3.º de 3");
  expect(of("Espalda").text).toBe("Empatas en cabeza");
  expect(of("Glúteo").text).toBe("Solo Ana");
  expect(of("Espalda").rows.map((r) => [r.person.name, r.place])).toEqual([["Nico", 1], ["Ana", 1]]);
});
it("primero los que más compartís, y lo que solo entrena uno no cuenta", () => {
  expect(list.map((m) => m.name)).toEqual(["Bíceps", "Pecho", "Espalda", "Glúteo"]);
  expect(groupMusclesLine(list)).toBe("Vas en cabeza en 2 de 3 músculos.");
  expect(groupMuscles(people, {})).toEqual([]);
});
