import { describe, expect, it } from "vitest";
import { clearFlatBackground } from "./removeBackground";

describe("clearFlatBackground", () => {
  it("borra el fondo liso conectado con el borde y conserva la figura", () => {
    const w = 40, h = 30, px = new Uint8ClampedArray(w * h * 4);
    for (let i = 0; i < w * h; i++) px.set([10, 10, 12, 255], i * 4);
    for (let y = 10; y < 20; y++) for (let x = 15; x < 25; x++) px.set([200, 200, 200, 255], (y * w + x) * 4);
    // Un hueco oscuro dentro de la figura no se borra (no toca el borde).
    px.set([10, 10, 12, 255], (15 * w + 20) * 4);
    const cleared = clearFlatBackground(px, w, h);
    const alpha = (x: number, y: number) => px[(y * w + x) * 4 + 3];
    expect(cleared).toBe(w * h - 100);
    expect(alpha(0, 0)).toBe(0);
    expect(alpha(20, 15)).toBe(255);
    expect(alpha(17, 12)).toBe(255);
  });
});
