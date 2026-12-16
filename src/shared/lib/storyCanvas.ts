import { BRAND_A, BRAND_P, BRAND_VIEWBOX } from "@/shared/components/ui/brand-mark";
import { BRAND_GOLD, INK, INK_TEXT } from "@/shared/lib/palette";
import { STORY, STORY_URL } from "@/shared/lib/shareStory";

/**
 * Piezas de dibujo de las historias para compartir (entreno y scan), comunes a las dos para que
 * salgan iguales: fondo, foto real fundida a negro, textos que caben en una línea, la cápsula
 * dorada, las cifras de apoyo y la firma (el AP y autopilotplan.com). Su gemelo en la app es
 * `ShareStory.swift`. La letra del sistema para el texto y cifras redondeadas (Nunito, como SF Rounded en la app).
 */
export const STORY_FONT = `-apple-system, BlinkMacSystemFont, "SF Pro Text", "Inter Variable", "Inter", system-ui, sans-serif`;
export const STORY_FIGURE = `"Nunito Variable", ${STORY_FONT}`;

/**
 * Tinta de las historias: una paleta por apariencia (oscura y clara), como la isla del entreno.
 * La oscura es la de siempre (negro con halo dorado y texto claro); la clara invierte fondo y texto
 * sobre el gris claro de la app y usa el dorado de texto legible. El dorado de marca se mantiene en el AP.
 */
export interface StoryInk {
  dark: boolean;
  /** Fondo de la historia (y a donde se funde la foto). */
  bg: string;
  /** Texto protagonista. */
  primary: string;
  /** Texto de apoyo. */
  secondary: string;
  /** Acento: cápsula, kicker y AP de la firma. */
  gold: string;
  /** Línea fina entre cifras. */
  separator: string;
  /** Halo dorado del fondo. */
  glow: string;
}

export const STORY_INK: Record<"dark" | "light", StoryInk> = {
  dark: {
    dark: true, bg: INK.base, primary: INK_TEXT.primary, secondary: INK_TEXT.secondary,
    gold: BRAND_GOLD, separator: "rgba(255,255,255,0.12)", glow: "rgba(216, 178, 94, 0.12)",
  },
  light: {
    // El gris claro de la app (#F2F2F7), tinta oscura y el dorado de texto del modo claro (#956A0F).
    dark: false, bg: "#F2F2F7", primary: "#161618", secondary: "#71717A",
    gold: "#956A0F", separator: "rgba(0,0,0,0.10)", glow: "rgba(198, 161, 91, 0.18)",
  },
};

const W = STORY.width;
const H = STORY.height;
const SIDE = STORY.side;
const MAX_W = W - SIDE * 2;

/** Espera a las fuentes de la marca para que el lienzo no salga con la del sistema. */
export async function loadStoryFonts(): Promise<void> {
  const fonts = typeof document !== "undefined" ? document.fonts : undefined;
  if (!fonts?.load) return;
  await Promise.all([
    `800 120px "Nunito Variable"`, `500 40px "Inter Variable"`, `600 40px "Inter Variable"`, `800 40px "Inter Variable"`,
  ].map((font) => fonts.load(font).catch(() => undefined)));
}

/** Monograma AP de la marca, a lo ancho del cuadro (x, y, size) y centrado en vertical. */
export function drawBrandA(ctx: CanvasRenderingContext2D, x: number, y: number, size: number, color = BRAND_GOLD) {
  const k = size / BRAND_VIEWBOX.width;
  ctx.save();
  ctx.translate(x, y + (size - BRAND_VIEWBOX.height * k) / 2); ctx.scale(k, k); ctx.translate(-BRAND_VIEWBOX.x, -BRAND_VIEWBOX.y);
  ctx.fillStyle = color;
  ctx.fill(new Path2D(BRAND_A)); ctx.fill(new Path2D(BRAND_P));
  ctx.restore();
}

/**
 * El icono de la app (cuadro dorado con luz arriba y el AP negro), la misma geometría que
 * `AppIconMark` y `scripts/gen-icon.mjs`: la marca completa en las tarjetas, nunca el AP suelto.
 */
export function drawAppIcon(ctx: CanvasRenderingContext2D, x: number, y: number, size: number) {
  ctx.save();
  ctx.beginPath(); ctx.roundRect(x, y, size, size, size * 0.2237);
  const gold = ctx.createLinearGradient(0, y, 0, y + size);
  gold.addColorStop(0, "#E6C574"); gold.addColorStop(0.5, "#D8B25E"); gold.addColorStop(1, "#C9A04E");
  ctx.fillStyle = gold; ctx.fill();
  const light = ctx.createLinearGradient(0, y, 0, y + size * 0.3);
  light.addColorStop(0, "rgba(255,255,255,0.22)"); light.addColorStop(1, "rgba(255,255,255,0)");
  ctx.fillStyle = light; ctx.fill();
  // El monograma ocupa el 64 % del ancho del cuadro, centrado, y va en negro.
  const k = (size * 0.64) / BRAND_VIEWBOX.width;
  ctx.translate(x + (size - BRAND_VIEWBOX.width * k) / 2 - BRAND_VIEWBOX.x * k,
                y + (size - BRAND_VIEWBOX.height * k) / 2 - BRAND_VIEWBOX.y * k);
  ctx.scale(k, k);
  ctx.fillStyle = "#0B0A0A";
  ctx.fill(new Path2D(BRAND_A)); ctx.fill(new Path2D(BRAND_P));
  ctx.restore();
}

/** Fondo de la historia con un halo dorado muy tenue arriba (≈12 %), detrás del visual. */
export function drawBackdrop(ctx: CanvasRenderingContext2D, ink: StoryInk = STORY_INK.dark) {
  ctx.fillStyle = ink.bg;
  ctx.fillRect(0, 0, W, H);
  const glow = ctx.createRadialGradient(W / 2, 470, 0, W / 2, 470, 640);
  glow.addColorStop(0, ink.glow);
  glow.addColorStop(1, "rgba(216, 178, 94, 0)");
  ctx.fillStyle = glow;
  ctx.fillRect(0, 0, W, H);
}

/** Carga una foto para el lienzo (con CORS para poder exportarlo); null si no llega a tiempo. */
export function loadStoryImage(src: string | null | undefined, timeoutMs = 6000): Promise<HTMLImageElement | null> {
  if (!src || typeof Image === "undefined") return Promise.resolve(null);
  return new Promise((resolve) => {
    const img = new Image();
    img.crossOrigin = "anonymous";
    img.decoding = "async";
    const timer = setTimeout(() => resolve(null), timeoutMs);
    img.onload = () => { clearTimeout(timer); resolve(img.naturalWidth > 0 ? img : null); };
    img.onerror = () => { clearTimeout(timer); resolve(null); };
    img.src = src;
  });
}

/**
 * Foto real a sangre arriba (recortada al hueco, con el sujeto un poco por encima del centro) y
 * fundida al fondo de la tinta desde `fadeFrom` hasta `visualEnd`: el texto de debajo siempre se lee.
 */
export function drawPhoto(ctx: CanvasRenderingContext2D, img: HTMLImageElement, ink: StoryInk = STORY_INK.dark) {
  const boxH = STORY.visualEnd;
  const scale = Math.max(W / img.naturalWidth, boxH / img.naturalHeight);
  const dw = img.naturalWidth * scale;
  const dh = img.naturalHeight * scale;
  ctx.save();
  ctx.beginPath(); ctx.rect(0, 0, W, boxH); ctx.clip();
  // Tratamiento de marca: saturación contenida y negros profundos.
  ctx.filter = "saturate(0.85) contrast(1.04)";
  ctx.drawImage(img, (W - dw) / 2, (boxH - dh) * 0.35, dw, dh);
  ctx.filter = "none";
  ctx.restore();
  const fade = ctx.createLinearGradient(0, STORY.fadeFrom, 0, boxH);
  fade.addColorStop(0, "rgba(0,0,0,0)");
  fade.addColorStop(0.55, ink.dark ? "rgba(0,0,0,0.62)" : "rgba(242,242,247,0.62)");
  fade.addColorStop(1, ink.bg);
  ctx.fillStyle = fade;
  ctx.fillRect(0, STORY.fadeFrom, W, boxH - STORY.fadeFrom + 1);
}

/** Texto centrado en `y` (centro de la línea) que se encoge hasta caber en una línea. */
export function centerText(ctx: CanvasRenderingContext2D, text: string, y: number, weight: number, size: number, min: number, color: string, family = STORY_FONT) {
  let s = size;
  ctx.font = `${weight} ${s}px ${family}`;
  while (ctx.measureText(text).width > MAX_W && s > min) { s -= 2; ctx.font = `${weight} ${s}px ${family}`; }
  let shown = text;
  while (ctx.measureText(shown).width > MAX_W && shown.length > 2) shown = `${shown.slice(0, -2).trimEnd()}…`;
  ctx.fillStyle = color; ctx.textAlign = "center"; ctx.textBaseline = "middle";
  ctx.fillText(shown, W / 2, y);
}

/** Hasta `max` líneas centradas desde `firstY`; la última termina en «…» si no cabe. */
export function wrapCentered(ctx: CanvasRenderingContext2D, text: string, firstY: number, lineHeight: number, max: number) {
  const words = text.split(/\s+/);
  const lines: string[] = [];
  let line = "";
  for (const word of words) {
    const next = line ? `${line} ${word}` : word;
    if (ctx.measureText(next).width <= MAX_W || !line) { line = next; continue; }
    lines.push(line);
    line = word;
    if (lines.length === max) break;
  }
  if (lines.length < max && line) lines.push(line);
  const cut = lines.length === max && lines.join(" ").length < text.length;
  if (cut) {
    let last = lines[max - 1];
    while (ctx.measureText(`${last}…`).width > MAX_W && last.includes(" ")) last = last.slice(0, last.lastIndexOf(" "));
    lines[max - 1] = `${last.replace(/[.,;:]$/, "")}…`;
  }
  ctx.textAlign = "center"; ctx.textBaseline = "middle";
  lines.forEach((l, i) => ctx.fillText(l, W / 2, firstY + i * lineHeight));
}

/** Cifra protagonista con su unidad al lado («12.450 kg», «7,5 /10»), centrada y en una línea. */
export function drawHeroFigure(ctx: CanvasRenderingContext2D, value: string, unit: string, baseline: number, size: number, ink: StoryInk = STORY_INK.dark) {
  let s = size;
  const unitFont = () => `600 ${Math.round(s * 0.27)}px ${STORY_FONT}`;
  const gap = () => (unit ? s * 0.08 : 0);
  const measure = () => {
    ctx.font = `800 ${s}px ${STORY_FIGURE}`; const a = ctx.measureText(value).width;
    ctx.font = unitFont(); const b = unit ? ctx.measureText(unit).width : 0;
    return a + b + gap();
  };
  while (measure() > MAX_W && s > 80) s -= 8;
  ctx.font = `800 ${s}px ${STORY_FIGURE}`; const nw = ctx.measureText(value).width;
  ctx.font = unitFont(); const uw = unit ? ctx.measureText(unit).width : 0;
  const x0 = W / 2 - (nw + uw + gap()) / 2;
  ctx.textAlign = "left"; ctx.textBaseline = "alphabetic";
  ctx.font = `800 ${s}px ${STORY_FIGURE}`; ctx.fillStyle = ink.primary;
  ctx.fillText(value, x0, baseline);
  if (unit) {
    ctx.font = unitFont(); ctx.fillStyle = ink.secondary;
    ctx.fillText(unit, x0 + nw + gap(), baseline);
  }
}

/** Cápsula dorada tenue centrada en `y` (el logro o el foco): el único acento junto al AP. */
export function drawCapsule(ctx: CanvasRenderingContext2D, label: string, y: number, ink: StoryInk = STORY_INK.dark) {
  let fs = 32;
  ctx.font = `600 ${fs}px ${STORY_FONT}`;
  while (ctx.measureText(label).width + 72 > MAX_W && fs > 24) { fs -= 1; ctx.font = `600 ${fs}px ${STORY_FONT}`; }
  let text = label;
  while (ctx.measureText(text).width + 72 > MAX_W && text.length > 4) text = `${text.slice(0, -2).trimEnd()}…`;
  const bw = ctx.measureText(text).width + 72, bh = 64, bx = (W - bw) / 2;
  ctx.fillStyle = ink.dark ? "rgba(216,178,94,0.14)" : "rgba(149,106,15,0.12)";
  ctx.beginPath(); ctx.roundRect(bx, y - bh / 2, bw, bh, bh / 2); ctx.fill();
  ctx.fillStyle = ink.gold; ctx.textAlign = "center"; ctx.textBaseline = "middle";
  ctx.fillText(text, W / 2, y + 1);
}

/** Dos o tres cifras de apoyo en columnas, sin cajas y separadas por líneas finas. */
export function drawStats(ctx: CanvasRenderingContext2D, stats: [string, string][], ink: StoryInk = STORY_INK.dark) {
  if (!stats.length) return;
  const cw = MAX_W / stats.length;
  stats.forEach(([value, label], i) => {
    const cx = SIDE + cw * i + cw / 2;
    if (i) { ctx.fillStyle = ink.separator; ctx.fillRect(SIDE + cw * i - 1, STORY.stats - 52, 2, STORY.statLabel - STORY.stats + 74); }
    ctx.textAlign = "center"; ctx.textBaseline = "middle";
    let s = 88;
    ctx.font = `800 ${s}px ${STORY_FIGURE}`;
    while (ctx.measureText(value).width > cw - 24 && s > 48) { s -= 4; ctx.font = `800 ${s}px ${STORY_FIGURE}`; }
    ctx.fillStyle = ink.primary;
    ctx.fillText(value, cx, STORY.stats);
    ctx.fillStyle = ink.secondary; ctx.font = `500 34px ${STORY_FONT}`;
    ctx.fillText(label, cx, STORY.statLabel);
  });
}

/**
 * Firma común a todo lo que sale de Autopilot (historias del entreno y del scan): el icono de la
 * app con el nombre al lado (el logo completo, nunca el AP suelto) y, debajo, la web.
 */
export function drawSignature(ctx: CanvasRenderingContext2D, ink: StoryInk = STORY_INK.dark) {
  const icon = 64;
  const gap = 22;
  ctx.font = `600 46px ${STORY_FONT}`;
  const nameW = ctx.measureText("Autopilot").width;
  const x0 = W / 2 - (icon + gap + nameW) / 2;
  drawAppIcon(ctx, x0, STORY.mark - icon / 2, icon);
  ctx.textAlign = "left"; ctx.textBaseline = "middle";
  ctx.fillStyle = ink.primary;
  ctx.fillText("Autopilot", x0 + icon + gap, STORY.mark);
  ctx.textAlign = "center";
  ctx.fillStyle = ink.secondary; ctx.font = `500 30px ${STORY_FONT}`;
  ctx.fillText(STORY_URL, W / 2, STORY.url);
}

/** Lienzo de 1080 × 1920 listo para dibujar. */
export function createStoryCanvas(): { canvas: HTMLCanvasElement; ctx: CanvasRenderingContext2D } {
  const canvas = document.createElement("canvas");
  canvas.width = W; canvas.height = H;
  const ctx = canvas.getContext("2d");
  if (!ctx) throw new Error("canvas unavailable");
  return { canvas, ctx };
}

/** PNG del lienzo (con respaldo para los WebKit en los que falla `toBlob`). */
export async function exportStory(canvas: HTMLCanvasElement): Promise<Blob> {
  const blob = await new Promise<Blob | null>((res) => {
    try { canvas.toBlob((b) => res(b), "image/png"); } catch { res(null); }
  });
  if (blob && blob.size > 0) return blob;
  return await (await fetch(canvas.toDataURL("image/png"))).blob();
}
