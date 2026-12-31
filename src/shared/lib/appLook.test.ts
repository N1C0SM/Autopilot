import { expect, it } from "vitest";
import { readFileSync } from "node:fs";
import { APP_ICONS, DEFAULT_LOOK, lookFaces, readAppLook } from "@/shared/lib/appLook";
import { AVATARS } from "@/shared/lib/avatarChoices";
import { ICON_THEMES } from "@/shared/components/ui/app-icon-mark";

it("lo que no se entiende vuelve a lo de casa y el predeterminado no se puede quitar", () => {
  expect(readAppLook(null)).toEqual(DEFAULT_LOOK);
  expect(readAppLook({ icon: "inventado", faces: ["javascript:alert(1)", "https://x/a.jpg", "https://x/a.jpg"] })).toEqual({ ...DEFAULT_LOOK, faces: ["https://x/a.jpg"] });
  expect(readAppLook({ icon: "noche", icons_off: ["noche", "sol"] })).toMatchObject({ icon: "noche", icons_off: ["sol"] });
  expect(lookFaces(readAppLook({ faces_off: ["duo"] })).map((item) => item.id)).toEqual(AVATARS.map((item) => item.id).filter((id) => id !== "duo"));
});
it("los iconos añadidos se pueden poner de predeterminado y los que no cuadran se ignoran", () => {
  const extra = { id: "x0a1b2c3d", title: "Navidad", url: "https://x/i.png" };
  expect(readAppLook({ icon: extra.id, icons: [extra, { id: "../a", title: "", url: "https://x/a.png" }] })).toMatchObject({ icon: extra.id, icons: [extra] });
  expect(readAppLook({ icon: extra.id, icons: [] }).icon).toBe("autopilot");
});
it("mismos iconos y colores que en la app", () => {
  const native = readFileSync("native/Autopilot/Features/Account/AccountView.swift", "utf8"), script = readFileSync("scripts/gen-icon.mjs", "utf8");
  expect(native).toContain(`case ${APP_ICONS.map((item) => item.id).join(", ")}`);
  for (const colors of Object.values(ICON_THEMES)) for (const color of colors.flat()) expect(script).toContain(color);
});
