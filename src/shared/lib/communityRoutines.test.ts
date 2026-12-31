import { describe, expect, it } from "vitest";
import { existsSync, readFileSync } from "node:fs";
import { figureImage, figureSlug } from "./bundledFigure";
import { COMMUNITY_ROUTINES, withoutAnimation } from "./communityRoutines";

describe("rutinas de la comunidad", () => {
  const rows = COMMUNITY_ROUTINES.flatMap((routine) => routine.days.flatMap((day) => (day.exercises ?? []).map((exercise) => [routine.name, exercise.name] as const)));

  it("cada ejercicio de cada rutina tiene animación en la web y en la app", () => {
    expect(COMMUNITY_ROUTINES).toHaveLength(7);
    for (const [routine, name] of rows) {
      const slug = figureSlug(name);
      expect(slug, `${routine}: ${name}`).not.toBeNull();
      expect(existsSync(`public${figureImage(name, false, true)}`), name).toBe(true);
      expect(existsSync(`native/Autopilot/Assets.xcassets/Figuras/fig-${slug}.dataset/${slug}.apfig`), name).toBe(true);
    }
  });

  it("avisa de los ejercicios sin animación y acepta la que se sube en Admin", () => {
    const days = [{ day: "Lunes", type: "gimnasio", exercises: [{ name: "Prensa" }, { name: "Sentadilla búlgara" }, { name: "Sentadilla búlgara" }] }] as never;
    expect(withoutAnimation(days)).toEqual(["Sentadilla búlgara"]);
    expect(withoutAnimation(days, { light: {}, dark: {}, plain: { "Sentadilla búlgara": { loop: "https://x/s.gif" } } })).toEqual([]);
    expect(COMMUNITY_ROUTINES.flatMap((routine) => withoutAnimation(routine.days))).toEqual([]);
  });

  it("son las mismas que las de la app", () => {
    const swift = readFileSync("native/Autopilot/Core/Training.swift", "utf8");
    const block = swift.slice(swift.indexOf("private static let push: [GymExercise]"), swift.indexOf("«Actualizar» (menú) tira la caché"));
    const names = new Set([...block.matchAll(/ex\("([^"]+)"/g)].map((match) => match[1]));
    expect([...names].sort()).toEqual([...new Set(rows.map(([, name]) => name))].sort());
    for (const routine of COMMUNITY_ROUTINES) expect(block).toContain(`name: "${routine.name}"`);
  });
});
