// @vitest-environment node
import { readFileSync, writeFileSync } from "node:fs";
import { removeWhiteBackground } from "@/shared/lib/removeBackground";

it("convierte el GIF de prueba sin rastro", async () => {
  const bytes = readFileSync("/private/var/folders/g1/k4_0gc053kl_rgwkl7xrc31w0000gp/T/opencode/video/sample.gif");
  const file = new File([bytes], "sample.gif", { type: "image/gif" });
  const out = await removeWhiteBackground(file);
  writeFileSync("/private/var/folders/g1/k4_0gc053kl_rgwkl7xrc31w0000gp/T/opencode/video/out.apng", Buffer.from(await out.arrayBuffer()));
}, 60000);
