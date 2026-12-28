import { useEffect, useMemo, useRef, useState } from "react";
import { Share, Download } from "lucide-react";
import { Button } from "@/shared/components/ui/button";
import { Spinner } from "@/shared/components/ui/spinner";
import { hapticSelection, hapticTap, isNative, shareFileOrImage } from "@/shared/lib/native";
import { toast } from "sonner";
import { groupedInt, muscleLine, sessionHighlight } from "@/shared/lib/workoutSummaryFormat";
import { STORY, workoutStoryStats } from "@/shared/lib/shareStory";
import {
  createStoryCanvas, drawBackdrop, drawPhoto, drawStoryText,
  exportStory, loadStoryFonts, loadStoryImage, STORY_FIGURE, STORY_FONT, STORY_INK, type StoryInk,
} from "@/shared/lib/storyCanvas";
import { useTheme } from "next-themes";

interface Props {
  /** Imagen que se comparte. Si se indica, no se muestra el selector. */
  variant?: Variant;
  /** Enseña la tarjeta tal como se comparte (la hoja final). */
  preview?: boolean;
  title: string;
  date: string;
  volumeKg: number;
  sets: number;
  exercises: number;
  records: string[];
  muscles: string[];
  muscleSetCounts?: Record<string, number>;
  previousVolumeKg?: number;
  /** Foto real de un ejercicio hecho (la del primero con series hechas); sin ella, las barras de músculos. */
  photo?: string | null;
  /** Duración real de la sesión (sin pausas), para la cifra de apoyo «Minutos». */
  durationMs?: number | null;
}

type Variant = "resumen" | "musculos";

const W = STORY.width;
const fmt = groupedInt;

/** Los músculos de la sesión como barras doradas, sin siluetas: el más trabajado manda la escala (`figures` en la app). */
function drawMuscleBars(ctx: CanvasRenderingContext2D, p: Props, ink: StoryInk) {
  const counts = p.muscleSetCounts || {};
  const list = [...p.muscles].sort((a, b) => (counts[b] || 0) - (counts[a] || 0)).slice(0, 5);
  const top = Math.max(1, ...Object.values(counts));
  const row = 92;
  const x = STORY.side, inner = W - STORY.side * 2;
  const y0 = STORY.figureTop + (STORY.figureHeight - list.length * row) / 2;
  list.forEach((name, i) => {
    const y = y0 + i * row;
    const n = counts[name] || 0;
    ctx.textBaseline = "alphabetic";
    ctx.textAlign = "left"; ctx.fillStyle = ink.primary; ctx.font = `600 38px ${STORY_FONT}`;
    ctx.fillText(name, x, y + 40);
    ctx.textAlign = "right"; ctx.fillStyle = ink.secondary; ctx.font = `800 40px ${STORY_FIGURE}`;
    ctx.fillText(Number.isInteger(n) ? String(n) : n.toFixed(1).replace(".", ","), x + inner, y + 40);
    ctx.fillStyle = ink.separator;
    ctx.beginPath(); ctx.roundRect(x, y + 56, inner, 12, 6); ctx.fill();
    ctx.globalAlpha = n >= 3 ? 1 : 0.5;
    ctx.fillStyle = ink.gold;
    ctx.beginPath(); ctx.roundRect(x, y + 56, Math.max(24, (inner * n) / top), 12, 6); ctx.fill();
    ctx.globalAlpha = 1;
  });
}

/** Volumen de hoy, o las series si la sesión es de peso corporal: nunca «0 kg». */
function heroFigure(p: Props): { label: string; value: string; unit: string } {
  if (p.volumeKg > 0) return { label: "Volumen total", value: fmt(p.volumeKg), unit: "kg" };
  return { label: "Series completadas", value: fmt(p.sets), unit: p.sets === 1 ? "serie" : "series" };
}

function muscleSubtitle(p: Props) {
  return muscleLine(p.muscles, p.muscleSetCounts) || "Sesión completada";
}

/**
 * Historia del entreno (1080 × 1920), igual que `WorkoutShareCard` en la app: arriba la foto real de un
 * ejercicio hecho (o, sin foto o en «Músculos», las barras de músculos) y debajo el bloque común de texto.
 */
export function drawWorkoutStory(ctx: CanvasRenderingContext2D, p: Props, variant: Variant, photo: HTMLImageElement | null, ink: StoryInk = STORY_INK.dark) {
  drawBackdrop(ctx, ink);
  if (variant === "resumen" && photo) drawPhoto(ctx, photo, ink);
  else drawMuscleBars(ctx, p, ink);

  const hero = heroFigure(p);
  drawStoryText(ctx, {
    eyebrow: p.date, title: p.title || "Sesión de hoy", subtitle: muscleSubtitle(p),
    ...hero, highlight: sessionHighlight(p), stats: workoutStoryStats(p),
  }, ink);
}

export async function renderStory(p: Props, variant: Variant, photo?: HTMLImageElement | null, ink: StoryInk = STORY_INK.dark): Promise<Blob> {
  await loadStoryFonts();
  const draw = async (img: HTMLImageElement | null) => {
    const { canvas, ctx } = createStoryCanvas();
    drawWorkoutStory(ctx, p, variant, img, ink);
    return exportStory(canvas);
  };
  try {
    return await draw(photo ?? null);
  } catch (error) {
    // Una foto sin permiso de CORS «mancha» el lienzo: se repite sin ella (con las barras de músculos).
    if (photo) return await draw(null);
    throw error;
  }
}

export function WorkoutStoryShare(props: Props) {
  const [busy, setBusy] = useState(false);
  const [chosenVariant, setActiveVariant] = useState<Variant>("resumen");
  const activeVariant = props.variant ?? chosenVariant;
  // La historia sigue la apariencia de la app (una oscura y una clara), como la isla del entreno.
  const { resolvedTheme } = useTheme();
  const ink = STORY_INK[resolvedTheme === "light" ? "light" : "dark"];
  // La foto y las fuentes se piden al abrir el resumen: al tocar «Compartir» ya están listas.
  const photoReady = useMemo(() => loadStoryImage(props.photo), [props.photo]);
  useEffect(() => { void loadStoryFonts(); }, []);

  const [card, setCard] = useState<string | null>(null);
  const latest = useRef(props);
  latest.current = props;
  useEffect(() => {
    if (!props.preview) return;
    let url: string | null = null;
    let active = true;
    void photoReady.then((img) => renderStory(latest.current, activeVariant, img, ink)).then((blob) => {
      if (!active) return;
      url = URL.createObjectURL(blob);
      setCard(url);
    }).catch(() => undefined);
    return () => { active = false; if (url) URL.revokeObjectURL(url); };
  }, [props.preview, activeVariant, ink, photoReady, props.records.length]);

  const download = (blob: Blob, filename: string) => {
    const url = URL.createObjectURL(blob);
    const a = document.createElement("a");
    a.href = url; a.download = filename; a.click();
    setTimeout(() => URL.revokeObjectURL(url), 2000);
  };

  // Texto enriquecido para compartir por WhatsApp / mensajes
  const shareText = () => {
    const lines: string[] = [];
    if (props.records.length) lines.push(`Nuevo récord: ${props.records[0]}`);
    if (props.volumeKg > 0) lines.push(`Volumen total: ${fmt(props.volumeKg)} kg`);
    lines.push(`${props.sets} ${props.sets === 1 ? "serie" : "series"} · ${props.exercises} ${props.exercises === 1 ? "ejercicio" : "ejercicios"}`);
    if (props.muscles.length) lines.push(props.muscles.slice(0, 3).join(", "));
    lines.push("Autopilot — autopilotplan.com");
    return lines.join("\n");
  };

  const run = async (mode: "share" | "download") => {
    if (busy) return;

    setBusy(true);

    try {
      const filename = `autopilot-entreno-${activeVariant}-${Date.now()}.png`;
      const blob = await renderStory(props, activeVariant, await photoReady, ink);

      if (mode === "download") {
        download(blob, filename);
        toast.success("Imagen descargada");
        setBusy(false);
        return;
      }

      // Desbloquear el botón ANTES de abrir el menú nativo
      // El menú nativo de iOS/Android puede tardar en resolverse o no resolverse nunca
      setBusy(false);

      // Compartir en background (fire-and-forget)
      shareFileOrImage({
        blob,
        filename,
        title: props.title || "Mi entrenamiento en Autopilot",
        text: shareText(),
      }).then(res => {
        if (res.shared) {
          toast.success("Compartido");
        } else if (res.downloaded) {
          toast.success("Imagen descargada");
        }
      }).catch((e: unknown) => {
        const name = (e as Error)?.name || "";
        const msg = (e as Error)?.message || "";

        if (name !== "AbortError" && !msg.toLowerCase().includes("cancel")) {
          toast.error("No se pudo compartir");
        }
      });

    } catch {
      toast.error("No se pudo crear la imagen. Inténtalo de nuevo.");
      setBusy(false);
    }
  };

  return (
    <div className="flex w-full min-w-0 flex-col gap-3">
      {props.preview && (
        <div className="mx-auto aspect-[9/16] h-[min(52dvh,520px)] overflow-hidden rounded-card bg-card">
          {card && <img src={card} alt={`Tarjeta de ${props.title || "tu entreno"}`} className="h-full w-full animate-in fade-in object-contain duration-200" />}
        </div>
      )}
      {/* Control segmentado: qué imagen se comparte (solo si no la decide la página del resumen). */}
      {!props.variant && <div className="grid h-11 grid-cols-2 rounded-full bg-card p-1" role="radiogroup" aria-label="Imagen para compartir">
        {(["resumen", "musculos"] as Variant[]).map((v) => (
          <button
            key={v}
            type="button"
            role="radio"
            aria-checked={activeVariant === v}
            onClick={() => { void hapticSelection(); setActiveVariant(v); }}
            className={`rounded-full type-footnote font-semibold transition-colors duration-200 ${
              activeVariant === v ? "btn-raised text-foreground" : "text-muted-foreground"
            }`}
          >
            {v === "resumen" ? "Resumen" : "Músculos"}
          </button>
        ))}
      </div>}

      {/* Una sola acción principal. En la app, la hoja de compartir ya incluye «Guardar imagen». */}
      <div className="flex w-full min-w-0 gap-2">
        <Button
          type="button"
          size="lg"
          disabled={busy}
          onClick={() => { void hapticTap(); void run("share"); }}
          className="min-w-0 flex-1 px-4"
        >
          {busy
            ? <Spinner size="sm" label="Creando imagen" className="text-primary-foreground [&>svg]:!size-full" />
            : <Share aria-hidden="true" />}
          <span className="truncate">Compartir</span>
        </Button>
        {!isNative() && (
          <Button
            type="button"
            variant="secondary"
            size="lg"
            disabled={busy}
            onClick={() => { void hapticTap(); void run("download"); }}
            className="w-[50px] shrink-0 px-0"
            aria-label="Descargar imagen"
          >
            <Download aria-hidden="true" />
          </Button>
        )}
      </div>
    </div>
  );
}
