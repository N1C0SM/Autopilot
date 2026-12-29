import { describe, expect, it } from "vitest";
import { samePrint } from "./photoPrint";

describe("samePrint", () => {
  const photo = Array.from({ length: 576 }, (_, i) => (i * 7) % 256);
  it("recognises the same photo after recompressing it, and not a different one", () => {
    expect(samePrint(photo, photo.map((v, i) => Math.min(255, v + (i % 3))))).toBe(true);
    expect(samePrint(photo, photo.map((v) => Math.max(0, v - 12)))).toBe(false);
    expect(samePrint([], [])).toBe(false);
  });
});
