import { describe, expect, it } from "vitest";
import { classifyThemeFile } from "./ThemeFolderImport";

describe("classifyThemeFile", () => {
  it("lleva fondo_blanco al modo claro y fondo_negro al oscuro, por carpeta", () => {
    expect(classifyThemeFile("fondos/fondo_blanco/imagenes/0001-2gPfomN.jpg")).toEqual({ mode: "light", kind: "image" });
    expect(classifyThemeFile("fondos/fondo_blanco/gifs/0001-2gPfomN.gif")).toEqual({ mode: "light", kind: "loop" });
    expect(classifyThemeFile("fondo_negro/imagenes/0002-Hy9D21L.jpg")).toEqual({ mode: "dark", kind: "image" });
    expect(classifyThemeFile("fondo_negro/gifs/0002-Hy9D21L.gif")).toEqual({ mode: "dark", kind: "loop" });
  });
  it("acepta también fondo_claro y fondo_oscuro", () => {
    expect(classifyThemeFile("fondos/fondo_claro/gifs/0001-a.gif")).toEqual({ mode: "light", kind: "loop" });
    expect(classifyThemeFile("fondos/fondo_oscuro/imagenes/0001-a.jpg")).toEqual({ mode: "dark", kind: "image" });
  });
  it("ignora lo que no está en una carpeta de apariencia", () => {
    expect(classifyThemeFile("otros/0001-2gPfomN.gif")).toBeNull();
    expect(classifyThemeFile("fondo_negro/.DS_Store")).toBeNull();
  });
});
