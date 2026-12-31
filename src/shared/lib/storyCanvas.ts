import { ICON_BOWL, ICON_DOWN, ICON_UP } from "@/shared/components/ui/app-icon-mark";
import { BRAND_SHADE, BRAND_VIEWBOX } from "@/shared/components/ui/brand-mark";
import { ACCENT, BRAND_GOLD, CARD_CANVAS, INK, INK_TEXT } from "@/shared/lib/palette";
import { STORY, STORY_URL } from "@/shared/lib/shareStory";

/**
 * Piezas de dibujo de las historias para compartir (entreno y scan), comunes a las dos para que
 * salgan iguales: fondo, foto real fundida a negro, el bloque de texto a la izquierda,
 * las cifras de apoyo y la firma (el AP y autopilotplan.com). Su gemelo en la app es
 * `ShareStory.swift`. La letra del sistema para el texto y para las cifras (la misma en la app).
 */
export const STORY_FONT = `-apple-system, BlinkMacSystemFont, "SF Pro Text", "Inter Variable", "Inter", system-ui, sans-serif`;
export const STORY_FIGURE = STORY_FONT;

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
    dark: true, bg: CARD_CANVAS.dark, primary: INK_TEXT.primary, secondary: INK_TEXT.secondary,
    gold: ACCENT.dark, separator: "rgba(255,255,255,0.12)", glow: "rgba(255, 244, 226, 0.10)",
  },
  light: {
    // El blanco roto de la app, tinta y el oliva de la marca.
    dark: false, bg: CARD_CANVAS.light, primary: "#171511", secondary: "#605C52",
    gold: ACCENT.light, separator: "rgba(0,0,0,0.10)", glow: "rgba(113, 132, 62, 0.12)",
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
    `800 120px "Inter Variable"`, `500 40px "Inter Variable"`, `600 40px "Inter Variable"`, `800 40px "Inter Variable"`,
  ].map((font) => fonts.load(font).catch(() => undefined)));
}

/** Un trazo de la A plegada, con sus esquinas suaves. */
const drawLeg = (ctx: CanvasRenderingContext2D, d: string, fill: string | CanvasGradient) => {
  const leg = new Path2D(d);
  ctx.fillStyle = fill; ctx.strokeStyle = fill; ctx.lineWidth = 28; ctx.lineJoin = "round";
  ctx.fill(leg); ctx.stroke(leg);
};

/** La A plegada de la marca, a lo ancho del cuadro (x, y, size) y centrada en vertical. */
export function drawBrandA(ctx: CanvasRenderingContext2D, x: number, y: number, size: number, color = BRAND_GOLD) {
  const k = size / BRAND_VIEWBOX.width;
  const alpha = ctx.globalAlpha;
  ctx.save();
  ctx.translate(x, y + (size - BRAND_VIEWBOX.height * k) / 2); ctx.scale(k, k); ctx.translate(-BRAND_VIEWBOX.x, -BRAND_VIEWBOX.y);
  // El trazo en sombra: el mismo color, oscurecido.
  drawLeg(ctx, ICON_BOWL, color);
  drawLeg(ctx, ICON_DOWN, color);
  ctx.globalAlpha = alpha * BRAND_SHADE; drawLeg(ctx, ICON_DOWN, "#000000");
  ctx.globalAlpha = alpha; drawLeg(ctx, ICON_UP, color);
  ctx.restore();
}

/** El icono de la app (AP plegado en oliva sobre negro), igual que `AppIconMark` y `scripts/gen-icon.mjs`. */
export function drawAppIcon(ctx: CanvasRenderingContext2D, x: number, y: number, size: number) {
  const k = size / 1024;
  const fade = (from: number[], to: number[], a: string, b: string) => {
    const g = ctx.createLinearGradient(from[0], from[1], to[0], to[1]);
    g.addColorStop(0, a); g.addColorStop(1, b);
    return g;
  };
  ctx.save();
  ctx.translate(x, y); ctx.scale(k, k);
  ctx.beginPath(); ctx.roundRect(0, 0, 1024, 1024, 1024 * 0.2237);
  ctx.fillStyle = fade([0, 0], [0, 1024], "#1A1915", "#0B0A08"); ctx.fill();
  ctx.translate(55.3, 49); ctx.scale(0.892, 0.892);
  drawLeg(ctx, ICON_BOWL, fade([0, 230], [0, 806], "#C9D698", "#AFBE78"));
  drawLeg(ctx, ICON_DOWN, fade([450, 230], [560, 806], "#566130", "#8D9C59"));
  drawLeg(ctx, ICON_UP, fade([0, 230], [0, 806], "#C9D698", "#AFBE78"));
  ctx.restore();
}

/** Fondo de la historia con un halo muy tenue arriba (≈12 %), detrás del visual. */
export function drawBackdrop(ctx: CanvasRenderingContext2D, ink: StoryInk = STORY_INK.dark) {
  ctx.fillStyle = ink.bg;
  ctx.fillRect(0, 0, W, H);
  const glow = ctx.createRadialGradient(W / 2, 470, 0, W / 2, 470, 640);
  glow.addColorStop(0, ink.glow);
  glow.addColorStop(1, "rgba(113, 132, 62, 0)");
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
  fade.addColorStop(0.55, ink.dark ? "rgba(0,0,0,0.62)" : "rgba(246,242,234,0.62)");
  fade.addColorStop(1, ink.bg);
  ctx.fillStyle = fade;
  ctx.fillRect(0, STORY.fadeFrom, W, boxH - STORY.fadeFrom + 1);
}

/** Línea de texto a la izquierda, centrada en `y`, que se encoge hasta caber. */
export function storyText(ctx: CanvasRenderingContext2D, text: string, y: number, weight: number, size: number, color: string, x: number = SIDE, max: number = MAX_W, family = STORY_FONT) {
  let s = size;
  const min = Math.round(size * 0.62);
  ctx.font = `${weight} ${s}px ${family}`;
  while (ctx.measureText(text).width > max && s > min) { s -= 2; ctx.font = `${weight} ${s}px ${family}`; }
  let shown = text;
  while (ctx.measureText(shown).width > max && shown.length > 2) shown = `${shown.slice(0, -2).trimEnd()}…`;
  ctx.fillStyle = color; ctx.textAlign = "left"; ctx.textBaseline = "middle";
  ctx.fillText(shown, x, y);
}

export interface StoryTextInput {
  eyebrow: string;
  title: string;
  subtitle: string;
  label: string;
  value: string;
  unit: string;
  highlight?: string | null;
  stats: [string, string][];
}

/**
 * Todo el texto de una historia (entreno, escáner y semana), siempre igual: contexto, título, su línea, una
 * cifra protagonista, lo que mejora en dorado, dos o tres cifras y la firma (`ShareStoryText` en la app).
 */
export function drawStoryText(ctx: CanvasRenderingContext2D, t: StoryTextInput, ink: StoryInk = STORY_INK.dark) {
  storyText(ctx, t.eyebrow, STORY.eyebrow, 500, 34, ink.secondary);
  storyText(ctx, t.title, STORY.title, 700, 76, ink.primary);
  storyText(ctx, t.subtitle, STORY.subtitle, 500, 38, ink.secondary);
  storyText(ctx, t.label, STORY.heroLabel, 500, 34, ink.secondary);
  drawHeroFigure(ctx, t.value, t.unit, STORY.hero, STORY.heroSize, ink);
  if (t.highlight) storyText(ctx, t.highlight, STORY.highlight, 600, 38, ink.gold);
  ctx.fillStyle = ink.separator;
  ctx.fillRect(SIDE, STORY.divider - 1, MAX_W, 2);
  drawStats(ctx, t.stats, ink);
  drawSignature(ctx, ink);
}

/** Cifra protagonista con su unidad al lado («12.450 kg», «7,5 /10»), a la izquierda y en una línea. */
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
  const x0 = SIDE;
  ctx.textAlign = "left"; ctx.textBaseline = "alphabetic";
  ctx.font = `800 ${s}px ${STORY_FIGURE}`; ctx.fillStyle = ink.primary;
  ctx.fillText(value, x0, baseline);
  if (unit) {
    ctx.font = unitFont(); ctx.fillStyle = ink.secondary;
    ctx.fillText(unit, x0 + nw + gap(), baseline);
  }
}

/** Dos o tres cifras de apoyo en tres columnas fijas, sin cajas ni líneas. */
export function drawStats(ctx: CanvasRenderingContext2D, stats: [string, string][], ink: StoryInk = STORY_INK.dark) {
  const cw = MAX_W / 3;
  stats.slice(0, 3).forEach(([value, label], i) => {
    storyText(ctx, value, STORY.stats, 800, 68, ink.primary, SIDE + cw * i, cw - 16, STORY_FIGURE);
    storyText(ctx, label, STORY.statLabel, 500, 32, ink.secondary, SIDE + cw * i, cw - 16);
  });
}

/** Firma común a todo lo que sale de Autopilot: el icono con el nombre a la izquierda y la web a la derecha. */
export function drawSignature(ctx: CanvasRenderingContext2D, ink: StoryInk = STORY_INK.dark) {
  const icon = 64;
  const gap = 20;
  const x0 = SIDE;
  drawAppIcon(ctx, x0, STORY.mark - icon / 2, icon);
  ctx.font = `600 40px ${STORY_FONT}`;
  ctx.textAlign = "left"; ctx.textBaseline = "middle";
  ctx.fillStyle = ink.primary;
  ctx.fillText("Autopilot", x0 + icon + gap, STORY.mark);
  ctx.textAlign = "right";
  ctx.fillStyle = ink.secondary; ctx.font = `500 32px ${STORY_FONT}`;
  ctx.fillText(STORY_URL, W - SIDE, STORY.url);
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
