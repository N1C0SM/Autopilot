import { expect, it } from "vitest";
import { directGroup, type FriendGroup } from "@/shared/lib/friendGroups";

it("el icono de arriba abre el chat solo cuando no hay duda de cuál", () => {
  const group = (id: string, joined = true) => ({ id, joined, name: id, mine: false, from_name: null, size: 1, people: [], waiting: [] }) as FriendGroup;
  expect(directGroup(null, [])).toBeNull();
  expect(directGroup([], [])).toBeNull();
  expect(directGroup([group("a")], [])?.id).toBe("a");
  expect(directGroup([group("a"), group("b", false)], ["a"])).toBeNull();
  expect(directGroup([group("a"), group("b")], [])).toBeNull();
  expect(directGroup([group("a"), group("b")], ["b"])?.id).toBe("b");
  expect(directGroup([group("a"), group("b")], ["a", "b"])).toBeNull();
});
