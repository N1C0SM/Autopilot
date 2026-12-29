import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { Download, Share } from "lucide-react";
import { toast } from "sonner";
import { bodyRegions, regionMuscles, smoothPath } from "@/app/components/dashboard/MuscleMapFigure";
import { Button } from "@/shared/components/ui/button";
import { Spinner } from "@/shared/components/ui/spinner";
import { hapticSelection, hapticTap, isNative, shareFileOrImage } from "@/shared/lib/native";
import { BRAND_GOLD } from "@/shared/lib/palette";
import { STORY_URL } from "@/shared/lib/shareStory";
import { drawBrandA, exportStory, loadStoryFonts, loadStoryImage, STORY_FONT } from "@/shared/lib/storyCanvas";
import { figureImage } from "@/shared/lib/bundledFigure";
import pantherWin from "@/shared/assets/mascotas/pantera-anima.webp";
import { cn } from "@/shared/lib/utils";
import { durationParts, groupedInt, kgText } from "@/shared/lib/workoutSummaryFormat";

interface Props {
  /** Una sola tarjeta con su botón (el resumen en línea); sin ella, el carrusel entero. */
  variant?: "resumen" | "musculos";
  title: string;
  volumeKg: number;
  sets: number;
  exercises: number;
  muscles: string[];
  muscleSetCounts?: Record<string, number>;
  durationMs?: number | null;
  /** Cada ejercicio hecho, con su mejor peso (o repeticiones) y sus series. */
  lines?: Array<{ text: string; detail: string; sets: number }>;
  record?: { name: string; value: string | null } | null;
}

type Fondo = "dark" | "yellow" | "light" | "clear";
const FONDOS: Array<[Fondo, string]> = [["dark", "Negro"], ["yellow", "Amarillo"], ["light", "Blanco"], ["clear", "Sin fondo"]];
type Stat = { label: string; value: string };
type Line = { text: string; detail: string; sets: number };
export type WorkoutCard =
  | { id: "resumen"; title: string; value: string; unit: string; stats: Stat[]; figure: string | null }
  | { id: "record"; name: string; value: string; unit: string }
  | { id: "musculos"; title: string; strong: string[]; soft: string[]; names: string[]; sets: string[] }
  | { id: "volumen"; kg: string; count: number; name: string; icon: string[] }
  | { id: "ejercicios"; title: string; lines: Line[] };

/** Póster de 1080 × 1350 (360 × 450 pt en la app, a ×3). */
const W = 1080, H = 1350;
const u = (pt: number) => pt * 3;
const POSTER = `Anton, "Arial Narrow", ${STORY_FONT}`;
const wheel = (x: number, y: number) => `M${x - 2} ${y}a2 2 0 1 0 4 0a2 2 0 1 0 -4 0`;

/** Con qué se compara lo levantado. Mismos pesos y textos que `WorkoutCard.equivalence` en la app. */
export const EQUIVALENTS: Array<{ kg: number; one: string; many: string; icon: string[] }> = [
  { kg: 41000, one: "un avión", many: "aviones", icon: ["M17.8 19.2 16 11l3.5-3.5C21 6 21.5 4 21 3c-1-.5-3 0-4.5 1.5L13 8 4.8 6.2c-.5-.1-.9.1-1.1.5l-.3.5c-.2.5-.1 1 .3 1.3L9 12l-2 3H4l-1 1 3 2 2 3 1-1v-3l3-2 3.5 5.3c.3.4.8.5 1.3.3l.5-.2c.4-.3.6-.7.5-1.2z"] },
  { kg: 12000, one: "un autobús", many: "autobuses", icon: ["M8 6v6", "M15 6v6", "M2 12h19.6", "M18 18h3s.5-1.7.8-2.8c.1-.4.2-.8.2-1.2 0-.4-.1-.8-.2-1.2l-1.4-5C20.1 6.8 19.1 6 18 6H4a2 2 0 0 0-2 2v10h3", "M9 18h5", wheel(7, 18), wheel(16, 18)] },
  { kg: 5000, one: "un camión", many: "camiones", icon: ["M14 18V6a2 2 0 0 0-2-2H4a2 2 0 0 0-2 2v11a1 1 0 0 0 1 1h2", "M15 18H9", "M19 18h2a1 1 0 0 0 1-1v-3.65a1 1 0 0 0-.22-.624l-3.48-4.35A1 1 0 0 0 17.52 8H14", wheel(17, 18), wheel(7, 18)] },
  { kg: 1500, one: "un coche", many: "coches", icon: ["M19 17h2c.6 0 1-.4 1-1v-3c0-.9-.7-1.7-1.5-1.9C18.7 10.6 16 10 16 10s-1.3-1.4-2.2-2.3c-.5-.4-1.1-.7-1.8-.7H5c-.6 0-1.1.4-1.4.9l-1.4 2.9A3.7 3.7 0 0 0 2 12v4c0 .6.4 1 1 1h2", "M9 17h6", wheel(7, 17), wheel(17, 17)] },
];
/** Un póster por idea: resumen, récord, músculos, con qué se compara lo levantado y ejercicios (`cards` en la app). */
export function workoutCards(p: Props): WorkoutCard[] {
  const time = p.durationMs && p.durationMs > 0 ? durationParts(p.durationMs) : null;
  const hasKg = p.volumeKg > 0;
  const title = p.title.split(" · ")[0] || "Entreno";
  const counts = p.muscleSetCounts ?? {};
  const order = [...p.muscles].sort((a, b) => (counts[b] ?? 0) - (counts[a] ?? 0));
  const cards: WorkoutCard[] = [{
    id: "resumen", title, value: groupedInt(hasKg ? p.volumeKg : p.sets), unit: hasKg ? "kg" : p.sets === 1 ? "serie" : "series",
    stats: [
      ...(time ? [{ label: time.unit === "h" ? "horas" : "min", value: time.value }] : []),
      { label: p.exercises === 1 ? "ejercicio" : "ejercicios", value: groupedInt(p.exercises) },
      ...(hasKg ? [{ label: p.sets === 1 ? "serie" : "series", value: groupedInt(p.sets) }] : []),
    ],
    figure: (p.lines ?? []).map((l) => figureImage(l.text, false, true)).find(Boolean) ?? null,
  }];
  if (p.record?.value) { const [value, unit = ""] = p.record.value.split(" "); cards.push({ id: "record", name: p.record.name, value, unit }); }
  if (order.length) cards.push({ id: "musculos", title, names: order.slice(0, 3), sets: order.slice(0, 3).map((m) => { const n = counts[m] ?? 0; return `${kgText(n)} ${n === 1 ? "serie" : "series"}`; }), strong: order.filter((m) => (counts[m] ?? 0) >= 3), soft: order.filter((m) => (counts[m] ?? 0) < 3) });
  const like = EQUIVALENTS.find((e) => p.volumeKg >= e.kg);
  if (like) { const count = Math.floor(p.volumeKg / like.kg); cards.push({ id: "volumen", kg: `${groupedInt(p.volumeKg)} kg`, count, name: count > 1 ? like.many : like.one.split(" ")[1], icon: like.icon }); }
  if (p.lines?.length) cards.push({ id: "ejercicios", title, lines: p.lines });
  return cards;
}

type Art = Record<string, HTMLImageElement | null>;
/** Lo que hay que tener cargado antes de dibujar: la letra de póster, las figuras y la pantera. */
async function loadArt(card: WorkoutCard, fondo: Fondo): Promise<Art> {
  const urls = card.id === "resumen" ? [card.figure ?? pantherWin] : card.id === "record" ? [pantherWin]
    : card.id === "ejercicios" ? card.lines.slice(0, 6).map((l) => figureImage(l.text, fondo !== "dark" && fondo !== "clear", false)).filter((x): x is string => !!x) : [];
  const [images] = await Promise.all([Promise.all(urls.map((url) => loadStoryImage(url))), document.fonts?.load?.("120px Anton").catch(() => undefined), loadStoryFonts()]);
  return Object.fromEntries(urls.map((url, i) => [url, images[i]]));
}

/** Dibuja un póster, igual que `WorkoutCard` en la app. */
export function drawWorkoutCard(ctx: CanvasRenderingContext2D, card: WorkoutCard, fondo: Fondo, art: Art = {}) {
  const paper = fondo === "light" || fondo === "yellow";
  const rgb = paper ? "14,14,16" : "255,255,255";
  const ink = `rgb(${rgb})`, soft = `rgba(${rgb},${fondo === "clear" ? 0.85 : 0.62})`;
  const accent = fondo === "yellow" ? "#0E0E10" : fondo === "light" ? "#0E0E10" : BRAND_GOLD;
  const pad = u(26), inner = W - pad * 2, mid = W / 2;
  ctx.clearRect(0, 0, W, H);
  if (fondo !== "clear") {
    ctx.fillStyle = fondo === "yellow" ? BRAND_GOLD : fondo === "light" ? "#F4F4F1" : "#0B0B0D"; ctx.fillRect(0, 0, W, H);
    const glow = ctx.createRadialGradient(mid, H * 0.56, 0, mid, H * 0.56, u(250));
    glow.addColorStop(0, fondo === "dark" ? "rgba(255,226,122,0.20)" : "rgba(255,255,255,0.55)"); glow.addColorStop(1, fondo === "dark" ? "rgba(255,226,122,0)" : "rgba(255,255,255,0)");
    ctx.fillStyle = glow; ctx.fillRect(0, 0, W, H);
  }
  const text = (value: string, x: number, y: number, size: number, weight: number, color: string, align: CanvasTextAlign = "left", max = inner) => {
    ctx.font = `${weight} ${u(size)}px ${STORY_FONT}`;
    let shown = value;
    while (ctx.measureText(shown).width > max && shown.length > 4) shown = `${shown.slice(0, -2).trimEnd()}…`;
    ctx.fillStyle = color; ctx.textAlign = align; ctx.textBaseline = "middle"; ctx.fillText(shown, x, y);
  };
  /** Letra de póster: ocupa `width` (o hasta `maxHeight` de alto). `y` es la línea base; devuelve su alto. */
  const poster = (value: string, x: number, y: number, width: number, maxHeight: number, color: string, align: CanvasTextAlign = "left") => {
    const shown = value.toUpperCase();
    ctx.font = `100px ${POSTER}`;
    const size = Math.min((width / ctx.measureText(shown).width) * 100, maxHeight / 0.86);
    ctx.font = `${size}px ${POSTER}`; ctx.fillStyle = color; ctx.textAlign = align; ctx.textBaseline = "alphabetic";
    ctx.fillText(shown, x, y);
    return size * 0.86;
  };
  const image = (img: HTMLImageElement | null | undefined, cx: number, bottom: number, height: number, width = Infinity) => {
    if (!img) return;
    const k = Math.min(height / img.naturalHeight, width / img.naturalWidth), w = img.naturalWidth * k, h = img.naturalHeight * k;
    ctx.imageSmoothingQuality = "high"; ctx.drawImage(img, cx - w / 2, bottom - h, w, h);
  };
  const eyebrow = (left: string, right = "") => {
    text(left, pad, u(38), 15, 700, ink, "left", inner * 0.62);
    if (right) text(right, W - pad, u(38), 15, 500, soft, "right", inner * 0.4);
  };
  const foot = H - u(34);

  if (card.id === "resumen") {
    eyebrow(card.title, card.unit === "kg" ? "kg levantados" : "completadas");
    poster(card.value, mid, u(188), inner, u(126), accent, "center");
    // La figura sale por delante del número, sin taparlo.
    image(art[card.figure ?? pantherWin], mid, u(346), u(card.figure ? 222 : 184), inner);
    const col = inner / card.stats.length;
    card.stats.forEach((stat, i) => {
      const x = pad + col * (i + 0.5);
      ctx.font = `${u(34)}px ${POSTER}`; ctx.fillStyle = ink; ctx.textAlign = "center"; ctx.textBaseline = "alphabetic"; ctx.fillText(stat.value, x, u(374));
      text(stat.label, x, u(387), 12, 500, soft, "center", col);
    });
  } else if (card.id === "record") {
    eyebrow("Nuevo récord", card.unit === "kg" ? "kg" : card.unit);
    poster(card.value, mid, u(212), inner, u(150), accent, "center");
    // La pantera, por delante de la marca.
    // Se desvanece abajo, donde va el nombre.
    const layer = document.createElement("canvas"); layer.width = W; layer.height = H;
    const lctx = layer.getContext("2d"), panther = art[pantherWin];
    if (lctx && panther) {
      const h = u(190), w = (panther.naturalWidth / panther.naturalHeight) * h;
      lctx.drawImage(panther, mid - u(26) - w / 2, u(372) - h, w, h);
      const fade = lctx.createLinearGradient(0, u(312), 0, u(360));
      fade.addColorStop(0, "#000"); fade.addColorStop(1, "rgba(0,0,0,0)");
      lctx.globalCompositeOperation = "destination-in"; lctx.fillStyle = fade; lctx.fillRect(0, 0, W, H);
      ctx.drawImage(layer, 0, 0);
    }
    poster(card.name, mid, u(382), inner, u(30), ink, "center");
  } else if (card.id === "musculos") {
    eyebrow(card.title, "Hoy tocaba");
    // Los tres nombres al mismo tamaño: el que cabe el más largo.
    ctx.font = `100px ${POSTER}`;
    const size = Math.min(u(66), ...card.names.map((name) => ((inner * 0.56) / ctx.measureText(name.toUpperCase()).width) * 100));
    card.names.forEach((name, i) => {
      const y = u(76) + size * 0.86 + i * (size * 0.86 + u(40));
      ctx.font = `${size}px ${POSTER}`; ctx.fillStyle = accent; ctx.globalAlpha = [1, 0.7, 0.45][i];
      ctx.textAlign = "left"; ctx.textBaseline = "alphabetic"; ctx.fillText(name.toUpperCase(), pad, y);
      ctx.globalAlpha = 1;
      text(card.sets[i], pad, y + u(15), 13, 500, soft);
    });
    const k = u(330) / 204, owner = regionMuscles([...card.strong, ...card.soft]);
    const back = card.names[0] && ["Espalda", "Dorsales", "Trapecios", "Romboides", "Lumbares", "Glúteos", "Isquiotibiales", "Gemelos"].includes(card.names[0]);
    ctx.save(); ctx.translate(W - u(14) - 100 * k * 0.9, u(60)); ctx.scale(k, k);
    for (const region of bodyRegions(back ? "back" : "front")) {
      const muscle = owner.get(region.muscle);
      ctx.fillStyle = muscle ? (paper ? "#0E0E10" : BRAND_GOLD) : ink;
      ctx.globalAlpha = muscle ? (card.strong.includes(muscle) ? 1 : 0.5) : 0.14;
      region.svgPoints.forEach((points) => ctx.fill(new Path2D(smoothPath(points))));
    }
    ctx.restore();
  } else if (card.id === "volumen") {
    eyebrow("He levantado", card.kg);
    const big = `${card.count} ${card.name}`;
    const height = poster(big, mid, u(62) + u(120), inner, u(120), accent, "center");
    // Uno por cada uno que has levantado, hasta nueve.
    const shown = Math.min(card.count, 9), cols = shown === 1 ? 1 : shown <= 4 ? 2 : 3, rows = Math.ceil(shown / cols);
    const top = u(62) + Math.max(height, u(120)) + u(14), area = u(388) - top;
    const cell = Math.min(inner / cols, area / rows / 0.72), size = cell * 0.86;
    for (let i = 0; i < shown; i++) {
      const row = Math.floor(i / cols), inRow = row === rows - 1 ? shown - cols * (rows - 1) : cols;
      const cx = mid + ((i % cols) - (inRow - 1) / 2) * cell, cy = top + area / 2 + (row - (rows - 1) / 2) * cell * 0.72;
      ctx.save(); ctx.translate(cx - size / 2, cy - size / 2); ctx.scale(size / 24, size / 24);
      ctx.strokeStyle = ink; ctx.lineWidth = 1.5; ctx.lineCap = "round"; ctx.lineJoin = "round";
      card.icon.forEach((d) => ctx.stroke(new Path2D(d)));
      ctx.restore();
    }
  } else {
    poster(card.title, pad, u(80), inner, u(52), accent);
    const rows = card.lines.slice(0, 6), step = u(46);
    rows.forEach((line, i) => {
      const y = u(118) + i * step, url = figureImage(line.text, paper, false);
      ctx.beginPath(); ctx.arc(pad + u(18), y, u(18), 0, Math.PI * 2); ctx.fillStyle = `rgba(${rgb},0.09)`; ctx.fill();
      const img = url ? art[url] : null;
      if (img) { ctx.save(); ctx.clip(); image(img, pad + u(18), y + u(17), u(34)); ctx.restore(); }
      else text(line.text.slice(0, 1), pad + u(18), y, 15, 700, soft, "center");
      ctx.font = `${u(19)}px ${POSTER}`;
      const detail = line.detail.toUpperCase(), right = ctx.measureText(detail).width;
      ctx.fillStyle = ink; ctx.textAlign = "right"; ctx.textBaseline = "middle"; ctx.fillText(detail, W - pad, y);
      text(line.text, pad + u(47), y - u(8), 15, 600, ink, "left", inner - u(57) - right);
      text(`${line.sets} ${line.sets === 1 ? "serie" : "series"}`, pad + u(47), y + u(10), 12, 500, soft);
    });
    if (card.lines.length > 6) text(`y ${card.lines.length - 6} más`, W - pad, u(60), 13, 500, soft, "right");
  }

  drawBrandA(ctx, pad, foot - u(11), u(22), fondo === "yellow" || fondo === "light" ? "#0E0E10" : BRAND_GOLD);
  text("Autopilot", pad + u(29), foot, 16, 700, ink);
  text(STORY_URL, W - pad, foot, 12, 500, soft, "right");
}

export async function renderCard(card: WorkoutCard, fondo: Fondo): Promise<Blob> {
  const art = await loadArt(card, fondo);
  const canvas = document.createElement("canvas");
  canvas.width = W; canvas.height = H;
  const ctx = canvas.getContext("2d");
  if (!ctx) throw new Error("canvas unavailable");
  drawWorkoutCard(ctx, card, fondo, art);
  return exportStory(canvas);
}

const CHECKER = "bg-[length:28px_28px] bg-[conic-gradient(#3d3d3d_25%,#4f4f4f_0_50%,#3d3d3d_0_75%,#4f4f4f_0)]";

function CardPreview({ card, fondo, label }: { card: WorkoutCard; fondo: Fondo; label: string }) {
  const ref = useRef<HTMLCanvasElement>(null);
  useEffect(() => {
    let active = true;
    void loadArt(card, fondo).then((art) => { const ctx = ref.current?.getContext?.("2d"); if (active && ctx) drawWorkoutCard(ctx, card, fondo, art); });
    return () => { active = false; };
  }, [card, fondo]);
  return <canvas ref={ref} width={W} height={H} role="img" aria-label={label} className={cn("aspect-[4/5] w-full rounded-[28px] border-[0.5px] border-foreground/10", fondo === "clear" && CHECKER)} />;
}

const NAMES: Record<WorkoutCard["id"], string> = { resumen: "Resumen", musculos: "Músculos", volumen: "Volumen", ejercicios: "Ejercicios", record: "Récord" };

/** Al terminar: las tarjetas se deslizan, se elige el fondo y se comparte. Nada más (`WorkoutCardsView` en la app). */
export function WorkoutStoryShare(props: Props) {
  const key = JSON.stringify(props);
  const cards = useMemo(() => {
    const all = workoutCards(JSON.parse(key) as Props);
    return props.variant ? all.filter((c) => c.id === props.variant) : all;
  }, [key, props.variant]);
  const [index, setIndex] = useState(0);
  const [fondo, setFondo] = useState<Fondo>("dark");
  const [busy, setBusy] = useState(false);
  const scroller = useRef<HTMLDivElement>(null);
  const card = cards[Math.min(index, cards.length - 1)] ?? workoutCards(props)[0];

  const goTo = useCallback((i: number) => {
    const el = scroller.current;
    el?.scrollTo?.({ left: i * el.clientWidth, behavior: "smooth" });
    setIndex(i);
  }, []);

  const run = async (mode: "share" | "download") => {
    if (busy) return;
    setBusy(true);
    try {
      const filename = `autopilot-${card.id}.png`;
      const blob = await renderCard(card, fondo);
      setBusy(false);
      if (mode === "download") {
        const url = URL.createObjectURL(blob);
        const a = document.createElement("a");
        a.href = url; a.download = filename; a.click();
        setTimeout(() => URL.revokeObjectURL(url), 2000);
        toast.success("Imagen descargada");
        return;
      }
      // El menú del sistema puede tardar o no resolverse: el botón ya está libre.
      shareFileOrImage({ blob, filename, title: props.title || "Mi entrenamiento en Autopilot" }).then((res) => {
        if (res.shared) toast.success("Compartido");
        else if (res.downloaded) toast.success("Imagen descargada");
      }).catch((e: unknown) => {
        const { name = "", message = "" } = (e ?? {}) as Error;
        if (name !== "AbortError" && !message.toLowerCase().includes("cancel")) toast.error("No se pudo compartir");
      });
    } catch {
      toast.error("No se pudo crear la imagen. Inténtalo de nuevo.");
      setBusy(false);
    }
  };

  return (
    <div className="flex w-full min-w-0 flex-col gap-5">
      {!props.variant && (
        <>
          <div ref={scroller} onScroll={(e) => { const el = e.currentTarget; if (el.clientWidth) setIndex(Math.min(cards.length - 1, Math.max(0, Math.round(el.scrollLeft / el.clientWidth)))); }}
            className="mx-auto flex w-full max-w-[420px] snap-x snap-mandatory overflow-x-auto overscroll-x-contain [scrollbar-width:none] [&::-webkit-scrollbar]:hidden">
            {cards.map((c) => <div key={c.id} className="w-full min-w-full shrink-0 snap-start snap-always px-1"><CardPreview card={c} fondo={fondo} label={`Tarjeta ${NAMES[c.id]}`} /></div>)}
          </div>
          <div className="flex justify-center gap-[7px]" role="group" aria-label={`Tarjeta ${index + 1} de ${cards.length}`}>
            {cards.map((c, i) => (
              <button key={c.id} type="button" aria-label={`Ver ${NAMES[c.id].toLowerCase()}`} aria-current={i === index || undefined} onClick={() => { void hapticSelection(); goTo(i); }}
                className={cn("relative h-[7px] w-[7px] rounded-full before:absolute before:-inset-x-1 before:-inset-y-4 before:content-['']", i === index ? "bg-foreground" : "bg-foreground/20")} />
            ))}
          </div>
          <div className="flex justify-center gap-3" role="radiogroup" aria-label="Fondo">
            {FONDOS.map(([value, label]) => (
              <button key={value} type="button" role="radio" aria-checked={fondo === value} onClick={() => { void hapticSelection(); setFondo(value); }} className="flex min-w-[62px] flex-col items-center gap-1.5">
                <span className={cn("rounded-full border-2 p-1", fondo === value ? "border-foreground" : "border-transparent")}>
                  <span className={cn("block h-[34px] w-[34px] rounded-full border border-foreground/20", value === "dark" ? "bg-[#0B0B0D]" : value === "yellow" ? "bg-[#FFE27A]" : value === "light" ? "bg-[#F4F4F1]" : "bg-[length:14px_14px] bg-[conic-gradient(#3d3d3d_25%,#4f4f4f_0_50%,#3d3d3d_0_75%,#4f4f4f_0)]")} />
                </span>
                <span className={cn("type-footnote", fondo === value ? "text-foreground" : "text-muted-foreground")}>{label}</span>
              </button>
            ))}
          </div>
        </>
      )}
      <div className="flex w-full min-w-0 gap-2">
        <Button type="button" size="lg" disabled={busy} onClick={() => { void hapticTap(); void run("share"); }} className="min-w-0 flex-1 px-4">
          {busy ? <Spinner size="sm" label="Creando imagen" className="text-primary-foreground [&>svg]:!size-full" /> : <Share aria-hidden="true" />}
          <span className="truncate">Compartir</span>
        </Button>
        {!isNative() && (
          <Button type="button" variant="secondary" size="lg" disabled={busy} onClick={() => { void hapticTap(); void run("download"); }} className="w-[50px] shrink-0 px-0" aria-label="Descargar imagen">
            <Download aria-hidden="true" />
          </Button>
        )}
      </div>
    </div>
  );
}
