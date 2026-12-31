import { expect, it } from "vitest";
import { readFileSync } from "node:fs";
import { APP_ICONS, DEFAULT_LOOK, lookFaces, readAppLook } from "@/shared/lib/appLook";
import { ICON_THEMES } from "@/shared/components/ui/app-icon-mark";

it("lo que no se entiende vuelve a lo de casa y el predeterminado no se puede quitar", () => {
  expect(readAppLook(null)).toEqual(DEFAULT_LOOK);
  expect(readAppLook({ icon: "inventado", faces: ["javascript:alert(1)", "https://x/a.jpg", "https://x/a.jpg"] })).toEqual({ ...DEFAULT_LOOK, faces: ["https://x/a.jpg"] });
  expect(readAppLook({ icon: "noche", icons_off: ["noche", "sol"] })).toMatchObject({ icon: "noche", icons_off: ["sol"] });
  expect(lookFaces(readAppLook({ faces_off: ["duo"] })).map((item) => item.id)).toEqual(["autopilot", "pantera", "tortuga"]);
});
it("mismos iconos y colores que en la app", () => {
  const native = readFileSync("native/Autopilot/Features/Account/AccountView.swift", "utf8"), script = readFileSync("scripts/gen-icon.mjs", "utf8");
  expect(native).toContain(`case ${APP_ICONS.map((item) => item.id).join(", ")}`);
  for (const colors of Object.values(ICON_THEMES)) for (const color of colors.flat()) expect(script).toContain(color);
});
