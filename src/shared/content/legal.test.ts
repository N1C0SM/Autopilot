import { describe, expect, it } from "vitest";
import { legalDocs } from "@/shared/content/legal";

const text = (hasCoach: boolean) => JSON.stringify(legalDocs(hasCoach));

describe("legal documents", () => {
  it("drops every Coach mention when the plan is hidden", () => {
    expect(text(false)).not.toMatch(/\bCoach\b/);
    expect(text(false)).not.toMatch(/entrenador/i);
  });

  it("keeps the Coach sections when the plan is published", () => {
    expect(text(true)).toMatch(/\bCoach\b/);
    expect(text(true)).toMatch(/entrenador/i);
  });

  it("still describes the service and the Plus price without Coach", () => {
    const docs = legalDocs(false);
    expect(Object.keys(docs)).toHaveLength(5);
    expect(JSON.stringify(docs.terminos)).toMatch(/14,99/);
  });
});
