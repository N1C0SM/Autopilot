import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { QUIZ_REPLIES, QUIZ_STEPS, daysReply, quizProgress } from "@/shared/lib/onboardingSteps";

const app = readFileSync("native/Autopilot/Features/Auth/OnboardingView.swift", "utf8");

describe("Cuestionario inicial con la pantera", () => {
  it("la app dice lo mismo que la web, en el mismo orden", () => {
    expect(app).toContain(`case ${QUIZ_STEPS.map((s) => (s.id === "try" ? "`try`" : s.id)).join(", ")}`);
    for (const { title, detail, panther } of QUIZ_STEPS) for (const text of [title, detail, panther]) expect(app, text).toContain(`"${text}"`);
    for (const [key, text] of Object.entries(QUIZ_REPLIES)) expect(app).toContain(`"${key}": "${text}"`);
  });
  it("la cuenta es lo último y se prueba una serie antes", () => {
    const ids = QUIZ_STEPS.map((s) => s.id);
    expect(ids.at(-1)).toBe("plan");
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
