import { useEffect, useState } from "react";
import { Share } from "lucide-react";
import { toast } from "sonner";
import { Button } from "@/shared/components/ui/button";
import { Spinner } from "@/shared/components/ui/spinner";
import { hapticTap, shareFileOrImage } from "@/shared/lib/native";
import { BRAND_GOLD, INK_TEXT } from "@/shared/lib/palette";
import { STORY } from "@/shared/lib/shareStory";
import { BRAND_PHOTOS } from "@/shared/lib/brandPhotos";
import {
  STORY_FONT, centerText, createStoryCanvas, drawBackdrop, drawHeroFigure, drawPhoto, drawSignature,
  exportStory, loadStoryFonts, STORY_INK, type StoryInk,
} from "@/shared/lib/storyCanvas";
import { useTheme } from "next-themes";
import {
  SCAN_SHARE_COPY, scanShareDate, scoreText, type ScanResultData,
} from "@/shared/lib/scanResultFormat";

/**
 * Imagen del scan para compartir (historia 1080 × 1920), con la misma rejilla y la misma firma
 * que la del entreno (`WorkoutStoryShare`) y la misma composición que `ScanShareCardView` en la
 * app: foto de marca arriba, fecha en dorado, «Mi análisis físico», la nota de físico en grande, el
 * qué mejorar y el AP al pie. Al compartir lleva tu foto (y la del objetivo si te comparas); al email, nunca.
 */

const W = STORY.width;
export type ScanStoryPhotos = {
  /** Tu foto del scan; sin ella, la foto de marca. */
  photo?: HTMLImageElement | null;
  /** Con objetivo: su foto y su nombre; la tarjeta pasa a «Yo vs …». */
  objectivePhoto?: HTMLImageElement | null;
  objectiveName?: string | null;
};

/** Una foto que cubre su caja (object-fit: cover), con el sujeto algo por encima del centro. */
function drawCover(ctx: CanvasRenderingContext2D, img: HTMLImageElement, x: number, y: number, w: number, h: number) {
  const k = Math.max(w / img.naturalWidth, h / img.naturalHeight);
  const dw = img.naturalWidth * k, dh = img.naturalHeight * k;
  ctx.save();
  ctx.beginPath(); ctx.rect(x, y, w, h); ctx.clip();
  ctx.drawImage(img, x + (w - dw) / 2, y + (h - dh) * 0.35, dw, dh);
  ctx.restore();
}

function drawVersus(ctx: CanvasRenderingContext2D, mine: HTMLImageElement | null, theirs: HTMLImageElement | null, name: string, ink: StoryInk) {
  const h = STORY.visualEnd, half = W / 2;
  if (mine) drawCover(ctx, mine, 0, 0, half - 2, h);
  if (theirs) drawCover(ctx, theirs, half + 2, 0, half - 2, h);
  const fade = ctx.createLinearGradient(0, STORY.fadeFrom, 0, h);
  fade.addColorStop(0, "rgba(0,0,0,0)"); fade.addColorStop(1, ink.bg);
  ctx.fillStyle = fade; ctx.fillRect(0, STORY.fadeFrom, W, h - STORY.fadeFrom);
  const label = (text: string, x: number, color: string) => {
    ctx.font = `800 30px ${STORY_FONT}`;
    const tw = ctx.measureText(text).width;
    ctx.fillStyle = "rgba(0,0,0,0.55)";
    ctx.beginPath(); ctx.roundRect(x, 36, tw + 48, 56, 28); ctx.fill();
    ctx.fillStyle = color; ctx.textAlign = "left"; ctx.textBaseline = "middle";
    ctx.fillText(text, x + 24, 65);
  };
  label("TÚ", 36, INK_TEXT.primary);
  label(name, half + 38, BRAND_GOLD);
}

/** «Qué mejorar»: las tres primeras, con el guion dorado de la app. */
function drawImprovements(ctx: CanvasRenderingContext2D, r: ScanResultData, ink: StoryInk) {
  const items = (r.improvements ?? []).map((i) => i?.label?.trim()).filter((t): t is string => !!t).slice(0, 3);
  if (!items.length) return;
  const x = STORY.side;
  ctx.textAlign = "left"; ctx.textBaseline = "alphabetic";
  ctx.fillStyle = ink.gold; ctx.font = `700 28px ${STORY_FONT}`;
  ctx.fillText("Qué mejorar", x, 1290);
  items.forEach((text, i) => {
    const y = 1360 + i * 64;
    ctx.fillStyle = ink.gold; ctx.fillRect(x, y - 14, 28, 5);
    ctx.fillStyle = ink.primary; ctx.font = `500 38px ${STORY_FONT}`;
    let t = text;
    while (ctx.measureText(t).width > W - x * 2 - 48 && t.length > 4) t = t.slice(0, -2);
    ctx.fillText(t === text ? t : `${t.trimEnd()}…`, x + 48, y);
  });
}

export function drawScanStory(ctx: CanvasRenderingContext2D, r: ScanResultData, date = new Date(), photos: ScanStoryPhotos & { brand?: HTMLImageElement | null } = {}, ink: StoryInk = STORY_INK.dark) {
  drawBackdrop(ctx, ink);
  const comparing = !!photos.objectivePhoto;
  const name = photos.objectiveName || "mi objetivo";
  if (comparing) drawVersus(ctx, photos.photo ?? photos.brand ?? null, photos.objectivePhoto ?? null, name, ink);
  else if (photos.photo ?? photos.brand) drawPhoto(ctx, (photos.photo ?? photos.brand)!, ink);

  centerText(ctx, scanShareDate(date), STORY.eyebrow, 700, 32, 26, ink.gold);
  centerText(ctx, comparing ? `Yo vs ${name}` : SCAN_SHARE_COPY.title, STORY.title, 800, 76, 48, ink.primary);
  centerText(ctx, SCAN_SHARE_COPY.subtitle, STORY.subtitle, 500, 38, 28, ink.secondary);
  const similarity = typeof r.similarity === "number" && r.similarity > 0 ? Math.round(r.similarity) : null;
  if (comparing && similarity !== null) {
    centerText(ctx, "Similitud", STORY.heroLabel, 600, 32, 26, ink.secondary);
    drawHeroFigure(ctx, String(similarity), "%", STORY.hero, STORY.heroSize, ink);
  } else {
    centerText(ctx, comparing ? "Tu físico" : SCAN_SHARE_COPY.hero, STORY.heroLabel, 600, 32, 26, ink.secondary);
    drawHeroFigure(ctx, scoreText(r.physique), typeof r.physique === "number" ? "/10" : "", STORY.hero, STORY.heroSize, ink);
  }
  drawImprovements(ctx, r, ink);
  drawSignature(ctx, ink);
}

function loadImage(src: string | null | undefined): Promise<HTMLImageElement | null> {
  if (!src) return Promise.resolve(null);
  return new Promise((resolve) => {
    const img = new Image();
    if (!src.startsWith("data:")) img.crossOrigin = "anonymous";
    img.onload = () => resolve(img);
    img.onerror = () => resolve(null);
    img.src = src;
  });
}

/** `photo`/`objectivePhoto` son URLs o `data:`; sin ellas sale la foto de marca (así va al email). */
export async function renderScanStory(r: ScanResultData, opts: { photo?: string | null; objectivePhoto?: string | null; objectiveName?: string | null } = {}, ink: StoryInk = STORY_INK.dark): Promise<Blob> {
  const [, brand, photo, objectivePhoto] = await Promise.all([
    loadStoryFonts(), loadImage(BRAND_PHOTOS.gym), loadImage(opts.photo), loadImage(opts.objectivePhoto),
  ]);
  const { canvas, ctx } = createStoryCanvas();
  drawScanStory(ctx, r, new Date(), { brand, photo, objectivePhoto, objectiveName: opts.objectiveName }, ink);
  return exportStory(canvas);
}

/** La misma imagen como `data:` (para subirla y enlazarla en el email del diagnóstico). */
export async function renderScanStoryDataUrl(r: ScanResultData): Promise<string> {
  const blob = await renderScanStory(r);
  return await new Promise<string>((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(reader.result as string);
    reader.onerror = reject;
    reader.readAsDataURL(blob);
  });
}

/** «Compartir resumen»: la hoja de compartir con la imagen (en la app la hoja ya trae «Guardar imagen»). */
export function ScanShareButton({ result, variant = "default", photo, objectivePhoto, objectiveName }: {
  result: ScanResultData;
  variant?: "default" | "secondary";
  /** Tu foto y, si te comparas, la del objetivo y su nombre (como la tarjeta de la app). */
  photo?: string | null;
  objectivePhoto?: string | null;
  objectiveName?: string | null;
}) {
  const [busy, setBusy] = useState(false);
  // La historia sigue la apariencia de la app (una oscura y una clara), como la isla del entreno.
  const { resolvedTheme } = useTheme();
  useEffect(() => { void loadStoryFonts(); }, []);
  const share = async () => {
    if (busy) return;
    void hapticTap();
    setBusy(true);
    try {
      const blob = await renderScanStory(result, { photo, objectivePhoto, objectiveName }, STORY_INK[resolvedTheme === "light" ? "light" : "dark"]);
      // Se libera el botón antes de abrir la hoja: en iOS puede no resolverse nunca.
      setBusy(false);
      shareFileOrImage({
        blob,
        filename: `autopilot-scan-${Date.now()}.png`,
        title: SCAN_SHARE_COPY.title,
        text: "Mi análisis físico con IA en autopilotplan.com/scan",
      }).then((res) => {
        if (res.downloaded) toast.success("Imagen descargada");
      }).catch((e: unknown) => {
        const name = (e as Error)?.name || "";
        const msg = (e as Error)?.message || "";
        if (name !== "AbortError" && !msg.toLowerCase().includes("cancel")) toast.error("No se pudo compartir");
      });
    } catch {
      toast.error("No se pudo crear la imagen. Inténtalo de nuevo.");
      setBusy(false);
    }
  };
  return (
    <Button type="button" size="lg" variant={variant} className="w-full" disabled={busy} onClick={() => void share()}>
      {busy
        ? <Spinner size="sm" label="Creando imagen" className={variant === "default" ? "text-primary-foreground" : undefined} />
        : <Share aria-hidden="true" />}
      Compartir resumen
    </Button>
  );
}
