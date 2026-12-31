// Mete en la app los iconos subidos en Admin → Iconos y fotos. iOS solo deja elegir iconos que van dentro de la app,
// así que hay que ejecutarlo antes de compilar una versión:
//
//   node scripts/pull-icons.mjs
//
// Lee la lista pública `site-assets/app-icons/index.json`, escribe un `AppIconX….appiconset` por icono, borra los que ya no
// están y apunta sus nombres en project.yml y en project.pbxproj.
import { mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const assets = resolve(ROOT, "native/Autopilot/Assets.xcassets");
const host = readFileSync(resolve(ROOT, "src/shared/integrations/supabase/client.ts"), "utf8").match(/https:\/\/[a-z]+\.supabase\.co/)[0];
const base = `${host}/storage/v1/object/public/site-assets/app-icons`;

const res = await fetch(`${base}/index.json?t=${Date.now()}`);
// Sin lista todavía (400/404) no hay nada que añadir; cualquier otro fallo no debe borrar los que ya están.
if (!res.ok && ![400, 404].includes(res.status)) throw new Error(`No se pudo leer la lista: ${res.status}`);
const icons = (res.ok ? await res.json() : []).filter((icon) => /^x[0-9a-f]{8}$/.test(icon.id));

const names = [];
for (const { id } of icons) {
  const file = await fetch(`${base}/${id}.png`);
  if (!file.ok) throw new Error(`No se pudo bajar ${id}: ${file.status}`);
  const name = `AppIconX${id.slice(1)}`, dir = resolve(assets, `${name}.appiconset`);
  mkdirSync(dir, { recursive: true });
  writeFileSync(resolve(dir, "ios-1024.png"), Buffer.from(await file.arrayBuffer()));
  writeFileSync(resolve(dir, "Contents.json"), `${JSON.stringify({ images: [{ filename: "ios-1024.png", idiom: "universal", platform: "ios", size: "1024x1024" }], info: { author: "xcode", version: 1 } }, null, 1)}\n`);
  names.push(name);
}
for (const dir of readdirSync(assets)) {
  const name = dir.match(/^(AppIconX[0-9a-f]{8})\.appiconset$/)?.[1];
  if (name && !names.includes(name)) rmSync(resolve(assets, dir), { recursive: true });
}
for (const path of ["native/project.yml", "native/Autopilot.xcodeproj/project.pbxproj"]) {
  const file = resolve(ROOT, path);
  writeFileSync(file, readFileSync(file, "utf8").replace(/(ALTERNATE_APPICON_NAMES(?::| =) ")([^"]*)"/g, (_, key, list) =>
    `${key}${[...list.split(" ").filter((name) => !/^AppIconX[0-9a-f]{8}$/.test(name)), ...names].join(" ")}"`));
}
console.log(icons.length ? `Iconos añadidos: ${icons.map((icon) => icon.title).join(", ")}` : "No hay iconos subidos.");
