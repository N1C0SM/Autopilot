// Iconos de Autopilot: AP plegado (31-12-2026). La A en luz, el palo que comparten en sombra y la P en luz; un solo símbolo,
// grande y de frente, sobre negro. La geometría es la de `ICON_UP`/`ICON_DOWN` en
// src/shared/components/ui/app-icon-mark.tsx (la misma que `FoldedA` en la app, .claude/design/marca.md).
//
//   node scripts/gen-icon.mjs
//
// Escribe el icono del iPhone y del Mac, los que se eligen en Ajustes › Apariencia, los de la web y la
// PWA (public/) y las fuentes de Capacitor para Android (resources/). Rasteriza con el
// Chromium de Playwright (devDependency), así el SVG se pinta igual que en la web.
import { chromium } from "@playwright/test";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { deflateSync } from "node:zlib";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import UPNG from "upng-js";

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const mark = readFileSync(resolve(ROOT, "src/shared/components/ui/app-icon-mark.tsx"), "utf8");
const path = (name) => mark.match(new RegExp(`${name} = "([^"]+)"`))[1];
const UP = path("ICON_UP");
const DOWN = path("ICON_DOWN");
const BOWL = path("ICON_BOWL");

// `Palette.background` / `--background`.
const BLACK = "#0B0A0A";

// Todo se dibuja en un lienzo de 1024 y se escala. El radio 229 es la máscara del iPhone (22,37 %).
// fondo (arriba, abajo), trazo en luz (arriba, abajo), trazo en sombra (junto al pliegue, abajo).
const DARK = ["#1A1915", "#0B0A08"], OLIVE = ["#C9D698", "#AFBE78"], SHADE = ["#566130", "#8D9C59"];
// `amarillo` y `sol` conservan su nombre interno (es el del icono instalado): hoy son «Oliva» y «Crema».
const THEMES = {
  autopilot: [DARK, OLIVE, SHADE],
  amarillo: [["#B9C686", "#9BAA66"], ["#1A1915", "#0B0A08"], ["#49522B", "#262A17"]],
  noche: [DARK, ["#FBF8F1", "#EAE5D9"], ["#878276", "#CBC5B8"]],
  blanco: [["#FBF8F1", "#EAE5D9"], ["#1A1915", "#0B0A08"], ["#7A766B", "#3B3932"]],
  sol: [["#FBF8F1", "#EAE5D9"], ["#87994F", "#71843E"], ["#3E4A20", "#5D6D32"]],
  sigilo: [DARK, ["#4B483F", "#3B3932"], ["#23211C", "#2F2D27"]],
  // Los más difíciles de ganar (`ACHIEVEMENT_REWARDS`), con su dibujo detrás del símbolo (`BACKDROP`).
  fuego: [["#2A140A", "#0E0806"], ["#FFC27A", "#F0761E"], ["#7A2C0C", "#B84A10"]],
  anual: [["#3F4A22", "#1F2611"], ["#FBF8F1", "#EAE5D9"], ["#8A9462", "#C4C6A8"]],
  espacio: [["#15140F", "#050504"], ["#FBF8F1", "#D8D2C4"], ["#5F5B50", "#9B9587"]],
  diamante: [["#FFFFFF", "#E4DFD2"], ["#1A1915", "#0B0A08"], ["#5C6839", "#3A4322"]],
};
/** Azar fijo: el cielo sale igual cada vez. */
const dice = (seed) => () => { seed = (seed * 16807) % 2147483647; return seed / 2147483647; };
const BACKDROP = {
  fuego: () => `<radialGradient id="bk" cx=".5" cy="1" r=".85"><stop offset="0" stop-color="#F0761E" stop-opacity=".75"/><stop offset=".55" stop-color="#B8400C" stop-opacity=".28"/><stop offset="1" stop-color="#B8400C" stop-opacity="0"/></radialGradient><rect width="1024" height="1024" fill="url(#bk)"/>`,
  // Una marca por cada semana del año.
  anual: () => Array.from({ length: 52 }, (_, i) => `<rect x="506" y="62" width="12" height="${i % 13 ? 40 : 66}" rx="6" fill="#C9D698" opacity="${i % 13 ? 0.75 : 1}" transform="rotate(${(i * 360) / 52} 512 512)"/>`).join(""),
  // El planeta visto desde arriba, y las estrellas.
  espacio: () => { const r = dice(77); return `${Array.from({ length: 70 }, () => `<circle cx="${(r() * 1024).toFixed(0)}" cy="${(r() * 780).toFixed(0)}" r="${(2 + r() * r() * 7).toFixed(1)}" fill="#FBF8F1" opacity="${(0.35 + r() * 0.6).toFixed(2)}"/>`).join("")}<linearGradient id="bk" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#AFBE78"/><stop offset=".12" stop-color="#566130"/><stop offset=".45" stop-color="#1D2210"/></linearGradient><circle cx="512" cy="1660" r="860" fill="url(#bk)"/>`; },
  // Un brillante de frente, con sus caras.
  diamante: () => { const p = (n, d) => { const a = ((n * 45 + 22.5) * Math.PI) / 180; return `${(512 + d * Math.cos(a)).toFixed(1)} ${(512 + d * Math.sin(a)).toFixed(1)}`; }; return Array.from({ length: 8 }, (_, i) => `<path d="M${p(i, 760)}L${p(i + 1, 760)}L${p(i + 0.5, 430)}Z" fill="#8B8370" opacity="${[0.12, 0.42, 0.2, 0.55, 0.16, 0.34, 0.1, 0.48][i]}"/><path d="M${p(i + 0.5, 430)}L${p(i + 1.5, 430)}L${p(i + 1, 760)}Z" fill="#9BAA66" opacity="${[0.6, 0.25, 0.8, 0.18, 0.5, 0.3, 0.7, 0.22][i]}"/>`).join(""); },
};
const stops = ([a, b]) => `<stop offset="0" stop-color="${a}"/><stop offset="1" stop-color="${b}"/>`;
let theme = "autopilot";
const defs = () => `<defs>
  <clipPath id="round"><rect width="1024" height="1024" rx="229"/></clipPath>
  <linearGradient id="tile" x1="0" y1="0" x2="0" y2="1">${stops(THEMES[theme][0])}</linearGradient>
  <linearGradient id="up" gradientUnits="userSpaceOnUse" x1="0" y1="230" x2="0" y2="806">${stops(THEMES[theme][1])}</linearGradient>
  <linearGradient id="down" gradientUnits="userSpaceOnUse" x1="450" y1="230" x2="560" y2="806">${stops(THEMES[theme][2])}</linearGradient>
</defs>`;

const tile = () => `<rect width="1024" height="1024" fill="url(#tile)"/>${BACKDROP[theme]?.() ?? ""}`;
const stroke = (d, fill) => `<path d="${d}" fill="${fill}" stroke="${fill}" stroke-width="28" stroke-linejoin="round"/>`;

/** El símbolo (826 de ancho en 1024) centrado en (cx, cy) y `width` de ancho. */
const glyph = (cx, cy, width) => {
  const k = width / 760;
  return `<g transform="translate(${cx - 512 * k} ${cy - 519 * k}) scale(${k})">${stroke(BOWL, "url(#up)")}${stroke(DOWN, "url(#down)")}${stroke(UP, "url(#up)")}</g>`;
};

const svg = (size, body) => `<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}" viewBox="0 0 1024 1024">${defs()}${body}</svg>`;
// Con la corona de marcas alrededor, el símbolo se recoge.
const icon = (ratio = 0.66) => `${tile()}${glyph(512, 512, 1024 * (theme === "anual" ? 0.52 : ratio))}`;

/** Cuadrado a sangre (iPhone, apple-touch): el sistema pone la máscara. */
const square = (size, ratio = 0.66) => svg(size, icon(ratio));
/** Ya redondeado, con las esquinas transparentes (pestaña del navegador, PWA, arranque). */
const rounded = (size, ratio = 0.66) => svg(size, `<g clip-path="url(#round)">${icon(ratio)}</g>`);
/** Adaptable (maskable / Android): a sangre y con el símbolo dentro de la zona segura. */
const adaptive = (size, ratio = 0.54) => svg(size, icon(ratio));

/** Mac: el squircle va dibujado en el icono (plantilla de Apple: 824 de 1024, radio 185,4) con su sombra. */
const mac = svg(1024, `<filter id="macshadow" x="-20%" y="-20%" width="140%" height="140%"><feDropShadow dx="0" dy="10" stdDeviation="10" flood-color="#000" flood-opacity="0.35"/></filter>
  <g filter="url(#macshadow)"><g transform="translate(100 100) scale(${824 / 1024})"><g clip-path="url(#round)">${icon()}</g></g></g>`);

// CHROMIUM_PATH: otro Chromium si el de Playwright no está instalado.
const browser = await chromium.launch(process.env.CHROMIUM_PATH ? { executablePath: process.env.CHROMIUM_PATH } : {});
const page = await browser.newPage();

/** SVG → PNG/WebP del tamaño pedido, en un canvas (conserva la transparencia del Mac). */
const raster = (svg, size, type = "image/png") => page.evaluate(async ({ svg, size, type }) => {
  const img = new Image();
  img.src = URL.createObjectURL(new Blob([svg], { type: "image/svg+xml" }));
  await img.decode();
  const canvas = document.createElement("canvas");
  canvas.width = canvas.height = size;
  const ctx = canvas.getContext("2d");
  ctx.imageSmoothingQuality = "high";
  ctx.drawImage(img, 0, 0, size, size);
  return canvas.toDataURL(type, 0.92).split(",")[1];
}, { svg, size, type }).then((b64) => Buffer.from(b64, "base64"));

/** PNG sin canal alfa (el App Store rechaza iconos de iPhone con transparencia). */
const flatPng = async (svg, size) => {
  const rgba = Buffer.from(await page.evaluate(async ({ svg, size }) => {
    const img = new Image();
    img.src = URL.createObjectURL(new Blob([svg], { type: "image/svg+xml" }));
    await img.decode();
    const canvas = document.createElement("canvas");
    canvas.width = canvas.height = size;
    const ctx = canvas.getContext("2d");
    ctx.imageSmoothingQuality = "high";
    ctx.drawImage(img, 0, 0, size, size);
    return Array.from(ctx.getImageData(0, 0, size, size).data);
  }, { svg, size }));
  const rows = Buffer.alloc(size * (size * 3 + 1));
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) rgba.copy(rows, y * (size * 3 + 1) + 1 + x * 3, (y * size + x) * 4, (y * size + x) * 4 + 3);
  }
  const crcTable = Array.from({ length: 256 }, (_, n) => { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; return c >>> 0; });
  const crc = (buf) => { let c = 0xffffffff; for (const b of buf) c = crcTable[(c ^ b) & 0xff] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
  const chunk = (type, data) => {
    const body = Buffer.concat([Buffer.from(type), data]);
    const out = Buffer.alloc(12 + data.length);
    out.writeUInt32BE(data.length, 0); body.copy(out, 4); out.writeUInt32BE(crc(body), 8 + data.length);
    return out;
  };
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(size, 0); ihdr.writeUInt32BE(size, 4); ihdr[8] = 8; ihdr[9] = 2; // 8 bits, RGB
  return Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), chunk("IHDR", ihdr), chunk("IDAT", deflateSync(rows, { level: 9 })), chunk("IEND", Buffer.alloc(0))]);
};

const write = async (svg, file, size, format = "png") => {
  if (process.env.ONLY && !file.includes(process.env.ONLY)) return;
  let data = format === "flat" ? await flatPng(svg, size) : await raster(svg, size, format === "webp" ? "image/webp" : "image/png");
  // Fuera de Xcode (que recomprime) el PNG va a 256 colores: los degradados del relieve pesan
  // 5 veces más sin que se note la diferencia, y public/ debe seguir ligero.
  if (format !== "webp" && !file.startsWith("native/")) {
    const png = UPNG.decode(data);
    data = Buffer.from(UPNG.encode(UPNG.toRGBA8(png), png.width, png.height, 256));
  }
  writeFileSync(resolve(ROOT, file), data);
  console.log("Escrito", file);
};

const icons = "native/Autopilot/Assets.xcassets/AppIcon.appiconset";
// iPhone: sin transparencia (App Store la rechaza).
await write(square(1024), `${icons}/ios-1024.png`, 1024, "flat");
for (const [name, size] of [
  ["16x16", 16], ["16x16@2x", 32], ["32x32", 32], ["32x32@2x", 64], ["128x128", 128],
  ["128x128@2x", 256], ["256x256", 256], ["256x256@2x", 512], ["512x512", 512], ["512x512@2x", 1024],
]) await write(mac, `${icons}/icon_${name}.png`, size);

// Iconos que se eligen en Ajustes › Apariencia (`AppIconChoice`), con su miniatura.
const assets = "native/Autopilot/Assets.xcassets";
for (const name of Object.keys(THEMES).filter((n) => n !== "autopilot")) {
  theme = name;
  const set = `${assets}/AppIcon${name[0].toUpperCase()}${name.slice(1)}.appiconset`, mini = `${assets}/icono-${name}.imageset`;
  for (const dir of [set, mini]) mkdirSync(resolve(ROOT, dir), { recursive: true });
  const info = { author: "xcode", version: 1 };
  writeFileSync(resolve(ROOT, `${set}/Contents.json`), JSON.stringify({ images: [{ filename: "ios-1024.png", idiom: "universal", platform: "ios", size: "1024x1024" }], info }, null, 1));
  writeFileSync(resolve(ROOT, `${mini}/Contents.json`), JSON.stringify({ images: [{ filename: `icono-${name}.png`, idiom: "universal" }], info }, null, 1));
  await write(square(1024), `${set}/ios-1024.png`, 1024, "flat");
  await write(square(240), `${mini}/icono-${name}.png`, 240, "flat");
  await write(square(240), `src/shared/assets/iconos/${name}.webp`, 240, "webp");
}
theme = "autopilot";
// El de siempre, como foto de perfil.
for (const file of [`${assets}/cara-autopilot.imageset/cara-autopilot.jpg`, "src/shared/assets/avatares/autopilot.jpg"]) {
  writeFileSync(resolve(ROOT, file), await raster(square(512), 512, "image/jpeg"));
}
await write(square(1024), "native/Autopilot/Assets.xcassets/Logo.imageset/logo.png", 1024, "flat");
// Pantalla de carga del iPhone: el símbolo solo sobre `LaunchBackground`.
for (const k of [1, 2, 3]) await write(svg(1024, glyph(512, 512, 880)), `${assets}/LaunchMark.imageset/launch-logo@${k}x.png`, 166 * k);
// Logo de las tarjetas para compartir (se pinta a 66 px como mucho): 256 px bastan.

// Web y PWA. En los tamaños pequeños la A crece para seguir leyéndose.
await write(square(180), "public/apple-touch-icon.png", 180, "flat");
await write(rounded(512), "public/favicon.png", 512);
await write(rounded(192), "public/pwa-192.png", 192);
await write(rounded(512), "public/pwa-512.png", 512);
// Maskable: la A dentro del círculo seguro (80 %).
await write(adaptive(512), "public/pwa-maskable-512.png", 512, "flat");
for (const size of [48, 72, 96, 128, 192, 256, 512]) {
  await write(adaptive(size, size <= 72 ? 0.6 : 0.54), `public/icons/icon-${size}.webp`, size, "webp");
}
// favicon.ico con 16, 32, 48 y 64 px (PNG dentro del ICO).
const ico = [];
for (const size of [16, 32, 48, 64]) ico.push(await raster(rounded(size, size <= 32 ? 0.78 : 0.7), size));
const header = Buffer.alloc(6 + 16 * ico.length);
header.writeUInt16LE(0, 0); header.writeUInt16LE(1, 2); header.writeUInt16LE(ico.length, 4);
let offset = header.length;
ico.forEach((png, i) => {
  const size = [16, 32, 48, 64][i];
  const entry = 6 + 16 * i;
  header.writeUInt8(size, entry); header.writeUInt8(size, entry + 1);
  header.writeUInt16LE(1, entry + 4); header.writeUInt16LE(32, entry + 6);
  header.writeUInt32LE(png.length, entry + 8); header.writeUInt32LE(offset, entry + 12);
  offset += png.length;
});
writeFileSync(resolve(ROOT, "public/favicon.ico"), Buffer.concat([header, ...ico]));
console.log("Escrito public/favicon.ico");

// Capacitor (Android): icono, primer plano adaptativo (zona segura de 66/108) y fondo.
await write(square(1024), "resources/icon.png", 1024, "flat");
await write(svg(1024, glyph(512, 512, 1024 * 0.46)), "resources/icon-foreground.png", 1024);
await write(svg(1024, tile()), "resources/icon-background.png", 1024, "flat");
// Splash de Android: el icono centrado sobre el negro, como el arranque del iPhone.
const splash = svg(2732, `<rect width="1024" height="1024" fill="${BLACK}"/><g transform="translate(${512 - 67} ${512 - 67}) scale(${134 / 1024})"><g clip-path="url(#round)">${icon()}</g></g>`);
await write(splash, "resources/splash.png", 2732);
await write(splash, "resources/splash-dark.png", 2732);

await browser.close();
