import { useEffect, useState } from "react";
import { Share } from "lucide-react";
import { toast } from "sonner";
import { Button } from "@/shared/components/ui/button";
import { Spinner } from "@/shared/components/ui/spinner";
import { hapticTap, shareFileOrImage } from "@/shared/lib/native";
import { INK_TEXT } from "@/shared/lib/palette";
import { STORY } from "@/shared/lib/shareStory";
import { BRAND_PHOTOS } from "@/shared/lib/brandPhotos";
import {
  centerText, createStoryCanvas, drawBackdrop, drawCapsule, drawHeroFigure, drawPhoto, drawSignature, drawStats,
  exportStory, loadStoryFonts,
} from "@/shared/lib/storyCanvas";
import {
  SCAN_SHARE_COPY, scanShareDate, scanShareFocus, scanShareStats, scoreText, type ScanResultData,
} from "@/shared/lib/scanResultFormat";

/**
 * Imagen del scan para compartir (historia 1080 × 1920), con la misma rejilla y la misma firma
 * que la del entreno (`WorkoutStoryShare`) y la misma composición que `ScanShareCardView` en la
 * app: foto de marca arriba, fecha en dorado, «Mi análisis físico», la nota de físico en grande, el
 * foco, tres cifras y el AP con autopilotplan.com al pie. Nunca lleva tus fotos.
 */

const W = STORY.width;
export function drawScanStory(ctx: CanvasRenderingContext2D, r: ScanResultData, date = new Date(), photo?: HTMLImageElement | null) {
  drawBackdrop(ctx);
  // Misma tarjeta que la del entreno: foto real de marca a sangre arriba, fundida a negro.
  if (photo) drawPhoto(ctx, photo);

  centerText(ctx, scanShareDate(date), STORY.eyebrow, 500, 36, 26, INK_TEXT.secondary);
  centerText(ctx, SCAN_SHARE_COPY.title, STORY.title, 800, 76, 48, INK_TEXT.primary);
  centerText(ctx, SCAN_SHARE_COPY.subtitle, STORY.subtitle, 500, 38, 28, INK_TEXT.secondary);
  centerText(ctx, SCAN_SHARE_COPY.hero, STORY.heroLabel, 600, 32, 26, INK_TEXT.secondary);
  drawHeroFigure(ctx, scoreText(r.physique), typeof r.physique === "number" ? "/10" : "", STORY.hero, STORY.heroSize);

  const focus = scanShareFocus(r);
  if (focus) drawCapsule(ctx, `${SCAN_SHARE_COPY.focus} · ${focus}`, STORY.highlight);

  drawStats(ctx, scanShareStats(r).map(([label, value]) => [value, label]));
  drawSignature(ctx);
}

/** La foto de marca (la del acceso); sin ella, la tarjeta sale igual sobre negro. */
function loadBrandPhoto(): Promise<HTMLImageElement | null> {
  return new Promise((resolve) => {
    const img = new Image();
    img.crossOrigin = "anonymous";
    img.onload = () => resolve(img);
    img.onerror = () => resolve(null);
    img.src = BRAND_PHOTOS.gym;
  });
}

export async function renderScanStory(r: ScanResultData): Promise<Blob> {
  const [, photo] = await Promise.all([loadStoryFonts(), loadBrandPhoto()]);
  const { canvas, ctx } = createStoryCanvas();
  drawScanStory(ctx, r, new Date(), photo);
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
export function ScanShareButton({ result, variant = "default" }: { result: ScanResultData; variant?: "default" | "secondary" }) {
  const [busy, setBusy] = useState(false);
  useEffect(() => { void loadStoryFonts(); }, []);
  const share = async () => {
    if (busy) return;
    void hapticTap();
    setBusy(true);
    try {
      const blob = await renderScanStory(result);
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
