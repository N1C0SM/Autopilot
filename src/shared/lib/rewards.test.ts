import { readFileSync } from "node:fs";
import { expect, it } from "vitest";
import { APP_ICONS } from "@/shared/lib/appLook";
import { AVATARS, avatarId, avatarMark } from "@/shared/lib/avatarChoices";
import { ACHIEVEMENTS } from "@/shared/lib/habit";
import { REST_SOUNDS } from "@/shared/lib/restAlarm";
import { ACHIEVEMENT_REWARDS, goalFor } from "@/shared/lib/rewards";

it("cada logro da algo distinto, y ese algo existe", () => {
  expect(ACHIEVEMENT_REWARDS.map((r) => r.achievement)).toEqual(ACHIEVEMENTS.map((a) => a.id));
  expect(new Set(ACHIEVEMENT_REWARDS.map((r) => `${r.kind}-${r.id}`)).size).toBe(ACHIEVEMENT_REWARDS.length);
  const real = { icon: APP_ICONS, face: AVATARS, sound: REST_SOUNDS, card: [{ id: "historia", title: "Mi historia" }] };
  for (const r of ACHIEVEMENT_REWARDS) expect(real[r.kind].find((x) => x.id === r.id)?.title, r.id).toBe(r.title);
  expect(goalFor("sound", "campana")).toBeUndefined();
});

it("la app reparte los mismos premios", () => {
  const swift = readFileSync("native/Autopilot/Core/Habit.swift", "utf8");
  const native = [...swift.matchAll(/\.init\(achievement: "(\w+)", kind: \.(\w+), id: "(\w+)", title: "([^"]+)"\)/g)].map(([, achievement, kind, id, title]) => ({ achievement, kind, id, title }));
  expect(native).toEqual(ACHIEVEMENT_REWARDS);
});

it("una foto ganada se reconoce, y quien no la conoce ve su mascota", () => {
  for (const { id } of AVATARS) expect(avatarId(`https://x/avatar.jpg?t=1${avatarMark(id)}`)).toBe(id);
  expect(avatarMark("selfie")).toBe("&d=selfie&m=tortuga");
});
