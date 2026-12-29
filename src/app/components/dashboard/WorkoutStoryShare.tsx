import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { Download, Share } from "lucide-react";
import { toast } from "sonner";
import { bodyRegions, regionMuscles, smoothPath } from "@/app/components/dashboard/MuscleMapFigure";
import { Button } from "@/shared/components/ui/button";
import { Spinner } from "@/shared/components/ui/spinner";
import { hapticSelection, hapticTap, isNative, shareFileOrImage } from "@/shared/lib/native";
import { BRAND_GOLD } from "@/shared/lib/palette";
import { STORY_URL } from "@/shared/lib/shareStory";
import { drawBrandA, exportStory, loadStoryFonts, STORY_FONT } from "@/shared/lib/storyCanvas";
import { cn } from "@/shared/lib/utils";
import { durationParts, groupedInt } from "@/shared/lib/workoutSummaryFormat";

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
  /** «4 × Press banca» y su mejor peso (o repeticiones). */
  lines?: Array<{ text: string; detail: string }>;
  record?: { name: string; value: string | null } | null;
}

type Fondo = "dark" | "light" | "clear";
const FONDOS: Array<[Fondo, string]> = [["dark", "Oscuro"], ["light", "Claro"], ["clear", "Sin fondo"]];
type Stat = { label: string; value: string };
export type WorkoutCard =
  | { id: "resumen"; title: string; stats: Stat[] }
  | { id: "musculos"; stats: Stat[]; strong: string[]; soft: string[] }
  | { id: "volumen"; kg: string; text: string; icon: string[] }
  | { id: "ejercicios"; title: string; lines: Array<{ text: string; detail: string }> }
  | { id: "record"; name: string; value: string | null };

const SIDE = 1080;
/** Las medidas de la app (`WorkoutCard`, 360 pt) por tres. */
const u = (pt: number) => pt * 3;
const wheel = (x: number, y: number) => `M${x - 2} ${y}a2 2 0 1 0 4 0a2 2 0 1 0 -4 0`;

/** Con qué se compara lo levantado. Mismos pesos y textos que `WorkoutCard.equivalence` en la app. */
export const EQUIVALENTS: Array<{ kg: number; one: string; many: string; icon: string[] }> = [
  { kg: 41000, one: "un avión", many: "aviones", icon: ["M17.8 19.2 16 11l3.5-3.5C21 6 21.5 4 21 3c-1-.5-3 0-4.5 1.5L13 8 4.8 6.2c-.5-.1-.9.1-1.1.5l-.3.5c-.2.5-.1 1 .3 1.3L9 12l-2 3H4l-1 1 3 2 2 3 1-1v-3l3-2 3.5 5.3c.3.4.8.5 1.3.3l.5-.2c.4-.3.6-.7.5-1.2z"] },
  { kg: 12000, one: "un autobús", many: "autobuses", icon: ["M8 6v6", "M15 6v6", "M2 12h19.6", "M18 18h3s.5-1.7.8-2.8c.1-.4.2-.8.2-1.2 0-.4-.1-.8-.2-1.2l-1.4-5C20.1 6.8 19.1 6 18 6H4a2 2 0 0 0-2 2v10h3", "M9 18h5", wheel(7, 18), wheel(16, 18)] },
  { kg: 5000, one: "un camión", many: "camiones", icon: ["M14 18V6a2 2 0 0 0-2-2H4a2 2 0 0 0-2 2v11a1 1 0 0 0 1 1h2", "M15 18H9", "M19 18h2a1 1 0 0 0 1-1v-3.65a1 1 0 0 0-.22-.624l-3.48-4.35A1 1 0 0 0 17.52 8H14", wheel(17, 18), wheel(7, 18)] },
  { kg: 1500, one: "un coche", many: "coches", icon: ["M19 17h2c.6 0 1-.4 1-1v-3c0-.9-.7-1.7-1.5-1.9C18.7 10.6 16 10 16 10s-1.3-1.4-2.2-2.3c-.5-.4-1.1-.7-1.8-.7H5c-.6 0-1.1.4-1.4.9l-1.4 2.9A3.7 3.7 0 0 0 2 12v4c0 .6.4 1 1 1h2", "M9 17h6", wheel(7, 17), wheel(17, 17)] },
];
const TROPHY = ["M6 9H4.5a2.5 2.5 0 0 1 0-5H6", "M18 9h1.5a2.5 2.5 0 0 0 0-5H18", "M4 22h16", "M10 14.66V17c0 .55-.47.98-.97 1.21C7.85 18.75 7 20.24 7 22", "M14 14.66V17c0 .55.47.98.97 1.21C16.15 18.75 17 20.24 17 22", "M18 2H6v7a6 6 0 0 0 12 0V2Z"];

/** Una idea por tarjeta: resumen, músculos, con qué se compara lo levantado, ejercicios y récord (`cards` en la app). */
export function workoutCards(p: Props): WorkoutCard[] {
  const time = p.durationMs && p.durationMs > 0 ? durationParts(p.durationMs) : null;
  const stats: Stat[] = [
    ...(time ? [{ label: "Duración", value: `${time.value} ${time.unit}` }] : []),
    ...(p.volumeKg > 0 ? [{ label: "Volumen", value: `${groupedInt(p.volumeKg)} kg` }] : []),
    { label: "Ejercicios", value: groupedInt(p.exercises) },
    { label: "Series", value: groupedInt(p.sets) },
  ];
  const title = p.title.split(" · ")[0] || "Entreno";
  const counts = p.muscleSetCounts ?? {};
  const like = EQUIVALENTS.find((e) => p.volumeKg >= e.kg);
  const times = like ? Math.floor(p.volumeKg / like.kg) : 0;
  const cards: WorkoutCard[] = [{ id: "resumen", title, stats }];
  if (p.muscles.length) {
    cards.push({
      id: "musculos", stats: stats.filter((s) => s.label !== "Ejercicios").slice(0, 3),
      strong: p.muscles.filter((m) => (counts[m] ?? 0) >= 3), soft: p.muscles.filter((m) => (counts[m] ?? 0) < 3),
    });
  }
  if (like) cards.push({ id: "volumen", kg: `${groupedInt(p.volumeKg)} kg`, text: `Como levantar ${times > 1 ? `${times} ${like.many}` : like.one}`, icon: like.icon });
  if (p.lines?.length) cards.push({ id: "ejercicios", title, lines: p.lines });
  if (p.record) cards.push({ id: "record", ...p.record });
  return cards;
}

/** Dibuja una tarjeta cuadrada de 1080, igual que `WorkoutCard` en la app. */
export function drawWorkoutCard(ctx: CanvasRenderingContext2D, card: WorkoutCard, fondo: Fondo) {
  const light = fondo === "light";
  const rgb = light ? "18,18,20" : "255,255,255";
  const ink = `rgb(${rgb})`, soft = `rgba(${rgb},${fondo === "clear" ? 0.8 : 0.55})`, accent = light ? "#F0B51A" : BRAND_GOLD;
  const pad = u(28), inner = SIDE - pad * 2, mid = SIDE / 2;
  ctx.clearRect(0, 0, SIDE, SIDE);
  if (fondo !== "clear") { ctx.fillStyle = light ? "#FFFFFF" : "#0E0E10"; ctx.fillRect(0, 0, SIDE, SIDE); }
  const text = (value: string, x: number, y: number, size: number, weight: number, color: string, align: CanvasTextAlign = "left", max = inner) => {
    let s = u(size);
    do { ctx.font = `${weight} ${s}px ${STORY_FONT}`; s -= 3; } while (ctx.measureText(value).width > max && s > u(size) * 0.55);
    ctx.fillStyle = color; ctx.textAlign = align; ctx.textBaseline = "middle";
    ctx.fillText(value, x, y);
  };
  const icon = (paths: string[], y: number, size: number) => {
    ctx.save();
    ctx.translate(mid - size / 2, y); ctx.scale(size / 24, size / 24);
    ctx.strokeStyle = accent; ctx.lineWidth = 1.6; ctx.lineCap = "round"; ctx.lineJoin = "round";
    paths.forEach((d) => ctx.stroke(new Path2D(d)));
    ctx.restore();
  };

  if (card.id === "resumen") {
    text(card.title, pad, u(76), 24, 700, ink);
    card.stats.forEach((stat, i) => {
      const x = pad + (i % 2) * (inner / 2), y = u(136) + Math.floor(i / 2) * u(78);
      text(stat.value, x, y, 28, 700, ink, "left", inner / 2 - u(8));
      text(stat.label, x, y + u(26), 14, 400, soft);
    });
  } else if (card.id === "musculos") {
    const col = inner / card.stats.length;
    card.stats.forEach((stat, i) => {
      text(stat.label, pad + col * (i + 0.5), u(38), 13, 400, soft, "center", col);
      text(stat.value, pad + col * (i + 0.5), u(60), 17, 700, ink, "center", col - u(6));
    });
    const height = u(188), k = height / 204, width = 104 * k;
    (["front", "back"] as const).forEach((side, i) => {
      const owner = regionMuscles([...card.strong, ...card.soft]);
      ctx.save();
      ctx.translate(mid + (i ? u(12) : -u(12) - width) + 2 * k, u(82) + 2 * k); ctx.scale(k, k);
      for (const region of bodyRegions(side)) {
        const muscle = owner.get(region.muscle);
        ctx.fillStyle = muscle ? accent : ink;
        ctx.globalAlpha = muscle ? (card.strong.includes(muscle) ? 1 : 0.45) : 0.16;
        region.svgPoints.forEach((points) => ctx.fill(new Path2D(smoothPath(points))));
      }
      ctx.restore();
    });
  } else if (card.id === "volumen") {
    text("Has levantado", mid, u(76), 17, 500, soft, "center");
    text(card.kg, mid, u(118), 50, 700, ink, "center");
    text(card.text, mid, u(160), 17, 500, soft, "center");
    icon(card.icon, u(184), u(96));
  } else if (card.id === "ejercicios") {
    text(card.title, pad, u(44), 24, 700, ink);
    card.lines.slice(0, 6).forEach((line, i) => {
      const y = u(88) + i * u(31);
      ctx.font = `500 ${u(16)}px ${STORY_FONT}`;
      const right = ctx.measureText(line.detail).width;
      // Todas al mismo tamaño: un nombre largo se corta con puntos.
      let name = line.text;
      while (ctx.measureText(name).width > inner - right - u(12) && name.length > 4) name = `${name.slice(0, -2).trimEnd()}…`;
      text(name, pad, y, 16, 500, ink);
      text(line.detail, SIDE - pad, y, 16, 500, soft, "right");
    });
    if (card.lines.length > 6) text(`y ${card.lines.length - 6} más`, pad, u(88) + 6 * u(31), 14, 400, soft);
  } else {
    icon(TROPHY, u(50), u(62));
    text("Nuevo récord", mid, u(142), 17, 500, soft, "center");
    if (card.value) text(card.value, mid, u(184), 50, 700, ink, "center");
    text(card.name, mid, card.value ? u(232) : u(184), 20, 600, ink, "center");
  }

  const foot = SIDE - u(38);
  drawBrandA(ctx, pad, foot - u(11), u(22), accent);
  text("Autopilot", pad + u(30), foot, 17, 700, ink);
  text(STORY_URL, SIDE - pad, foot, 13, 500, soft, "right");
}

const makeCanvas = () => {
  const canvas = document.createElement("canvas");
  canvas.width = SIDE; canvas.height = SIDE;
  return canvas;
};

export async function renderCard(card: WorkoutCard, fondo: Fondo): Promise<Blob> {
  await loadStoryFonts();
  const canvas = makeCanvas();
  const ctx = canvas.getContext("2d");
  if (!ctx) throw new Error("canvas unavailable");
  drawWorkoutCard(ctx, card, fondo);
  return exportStory(canvas);
}

const CHECKER = "bg-[length:28px_28px] bg-[conic-gradient(#3d3d3d_25%,#4f4f4f_0_50%,#3d3d3d_0_75%,#4f4f4f_0)]";

function CardPreview({ card, fondo, label }: { card: WorkoutCard; fondo: Fondo; label: string }) {
  const ref = useRef<HTMLCanvasElement>(null);
  useEffect(() => {
    let active = true;
    const paint = () => { const ctx = ref.current?.getContext?.("2d"); if (active && ctx) drawWorkoutCard(ctx, card, fondo); };
    paint();
    void loadStoryFonts().then(paint);
    return () => { active = false; };
  }, [card, fondo]);
  return <canvas ref={ref} width={SIDE} height={SIDE} role="img" aria-label={label} className={cn("aspect-square w-full rounded-[28px] border-[0.5px] border-foreground/10", fondo === "clear" && CHECKER)} />;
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
          <div className="flex justify-center gap-6" role="radiogroup" aria-label="Fondo">
            {FONDOS.map(([value, label]) => (
              <button key={value} type="button" role="radio" aria-checked={fondo === value} onClick={() => { void hapticSelection(); setFondo(value); }} className="flex min-w-[62px] flex-col items-center gap-1.5">
                <span className={cn("rounded-full border-2 p-1", fondo === value ? "border-foreground" : "border-transparent")}>
                  <span className={cn("block h-[34px] w-[34px] rounded-full border border-foreground/20", value === "dark" ? "bg-[#0E0E10]" : value === "light" ? "bg-white" : "bg-[length:14px_14px] bg-[conic-gradient(#3d3d3d_25%,#4f4f4f_0_50%,#3d3d3d_0_75%,#4f4f4f_0)]")} />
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
