import { readFileSync } from "node:fs";
import { expect, it } from "vitest";
import { LEGAL_LAST_UPDATED, legalDocs } from "@/shared/content/legal";

it("los textos legales del iPhone son los de la web", () => {
  const app = JSON.parse(readFileSync("native/Autopilot/Assets.xcassets/legal.dataset/legal.json", "utf8"));
  expect(app.updated).toBe(LEGAL_LAST_UPDATED);
  expect(app.docs).toEqual(JSON.parse(JSON.stringify(legalDocs(false))));
});
