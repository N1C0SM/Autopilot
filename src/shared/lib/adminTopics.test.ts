import { expect, it } from "vitest";
import { readFileSync } from "node:fs";
import { ADMIN_NAV_GROUPS } from "@/app/components/admin/adminNav";
import { ADMIN_HELLO, ADMIN_TOPICS, ADMIN_UNKNOWN, findAdminTopic } from "@/shared/lib/adminTopics";

it("conoce todas las secciones del panel, con su nombre", () => {
  const nav = ADMIN_NAV_GROUPS.flatMap((group) => group.items).filter((item) => !["dashboard", "account"].includes(item.section));
  expect(ADMIN_TOPICS.map(({ section, title }) => `${section} ${title}`).sort()).toEqual(nav.map(({ section, title }) => `${section} ${title}`).sort());
});
it("sin IA manda a la sección que toca", () => {
  expect(findAdminTopic("cuánto gano al mes??")?.section).toBe("money");
  expect(findAdminTopic("cómo cambio el icono de la app")?.section).toBe("look");
  expect(findAdminTopic("hola")).toBeNull();
});
it("la app dice lo mismo", () => {
  const native = ["Other/OtherViews.swift", "Shell/RootView.swift"].map((file) => readFileSync(`native/Autopilot/Features/${file}`, "utf8")).join("\n");
  for (const text of [ADMIN_HELLO, ADMIN_UNKNOWN, ...ADMIN_TOPICS.map((topic) => topic.about)]) expect(native).toContain(text);
  for (const { keys } of ADMIN_TOPICS) expect(native).toContain(`[${keys.map((key) => `"${key}"`).join(", ")}]`);
});
