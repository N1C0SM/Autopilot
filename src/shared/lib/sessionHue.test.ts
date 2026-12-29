import { describe, expect, it } from "vitest";
import { sessionHue } from "./sessionHue";

describe("sessionHue", () => {
  it("gives each kind of session its own colour", () => {
    expect(sessionHue(["Press banca"])).toBe("push");
    expect(sessionHue(["Sin figura", "Jalón al pecho"])).toBe("pull");
    expect(sessionHue(["Abductores en máquina"])).toBe("legs");
    expect(sessionHue(["Crunch en polea"])).toBe("core");
    expect(sessionHue(["Paseo suave"])).toBe("rest");
    expect(sessionHue([])).toBe("core");
  });
});
