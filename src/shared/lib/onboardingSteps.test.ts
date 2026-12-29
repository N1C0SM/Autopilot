import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { ACCOUNT_COPY, QUIZ_REPLIES, QUIZ_STEPS, daysReply, quizProgress, withName } from "@/shared/lib/onboardingSteps";
import { PANTHER_GLSL, RIG } from "@/shared/lib/pantherRig";

const app = readFileSync("native/Autopilot/Features/Auth/OnboardingView.swift", "utf8");

describe("Cuestionario inicial con la pantera", () => {
  it("la app dice lo mismo que la web, en el mismo orden", () => {
    expect(app).toContain(`case ${QUIZ_STEPS.map((s) => (s.id === "try" ? "`try`" : s.id)).join(", ")}`);
    for (const { title, detail, panther } of QUIZ_STEPS) for (const text of [title, detail, panther]) expect(app, text).toContain(`"${text}"`);
    for (const [key, text] of Object.entries(QUIZ_REPLIES)) expect(app).toContain(`"${key}": "${text}"`);
  });
  it("te llama por tu nombre y no te lo vuelve a pedir en la cuenta", () => {
    expect(withName("Nico", "¿Qué quieres conseguir?")).toBe("Nico, ¿qué quieres conseguir?");
    expect(withName("Nico", "¡Tu plan está listo!")).toBe("Nico, ¡tu plan está listo!");
    expect(withName("", "¿Qué quieres conseguir?")).toBe("¿Qué quieres conseguir?");
    for (const text of [ACCOUNT_COPY.title, ACCOUNT_COPY.titleAlone, ACCOUNT_COPY.detail, ACCOUNT_COPY.codeTitle, ACCOUNT_COPY.button]) expect(app, text).toContain(text);
  });
  it("la pantera se mueve igual en la web y en la app", () => {
    const native = readFileSync("native/Autopilot/Features/Other/OtherViews.swift", "utf8");
    const lines = native.split("\n").map((l) => l.trim()).join("\n");
    expect(lines).toContain(PANTHER_GLSL.split("\n").map((l) => l.trim()).join("\n"));
    for (const [name, r] of Object.entries(RIG)) {
      expect(native).toContain(`"pantera-${name}": PantherRig(size: [${r.size.join(", ")}], eyes: [${r.eyes.join(", ")}], mouth: [${r.mouth.join(", ")}], neck: [${r.neck.join(", ")}]`);
    }
  });
  it("la cuenta es lo último y se prueba una serie antes", () => {
    const ids = QUIZ_STEPS.map((s) => s.id);
    expect(ids[ids.length - 1]).toBe("plan");
    expect(ids.indexOf("try")).toBeLessThan(ids.indexOf("plan"));
  });
  it("el avance empieza empezado y acaba lleno", () => {
    expect(quizProgress(0)).toBeGreaterThan(0);
    expect(quizProgress(QUIZ_STEPS.length - 1)).toBe(1);
  });
  it("contesta a los días elegidos", () => {
    expect(daysReply(1)).toBeNull();
    expect(daysReply(3)).toContain("3 días");
    expect(daysReply(7)).toContain("descansar");
  });
});
