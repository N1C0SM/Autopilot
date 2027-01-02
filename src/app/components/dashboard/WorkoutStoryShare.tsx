import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { Download, Share } from "lucide-react";
import { toast } from "sonner";
import { bodyRegions, regionMuscles } from "@/app/components/dashboard/MuscleMapFigure";
import { Button } from "@/shared/components/ui/button";
import { Spinner } from "@/shared/components/ui/spinner";
import SendToGroup from "@/app/components/habit/SendToGroup";
import { hapticSelection, hapticTap, isNative, shareFileOrImage } from "@/shared/lib/native";
import { ACCENT, CARD_CANVAS } from "@/shared/lib/palette";
import { STORY_URL } from "@/shared/lib/shareStory";
import { drawBrandA, exportStory, loadStoryFonts, loadStoryImage, STORY_FONT } from "@/shared/lib/storyCanvas";
import { useLightMedia } from "@/shared/lib/exerciseLightMedia";
import { figureImage, isFigure } from "@/shared/lib/bundledFigure";
import pantherWin from "@/shared/assets/mascotas/pantera-anima.webp";
import avion from "@/shared/assets/vehiculos/avion.webp";
import autobus from "@/shared/assets/vehiculos/autobus.webp";
import camion from "@/shared/assets/vehiculos/camion.webp";
import coche from "@/shared/assets/vehiculos/coche.webp";
import { MedalReveal } from "@/app/components/habit/MedalReveal";
import { cn } from "@/shared/lib/utils";
import { achievementBadge, type HabitAchievement } from "@/shared/lib/habit";
import { type GroupSide, winLines } from "@/shared/lib/groupMuscles";
import { RANK_COLORS, RANK_NAMES } from "@/shared/lib/muscleRanks";
import type { WorkoutWins } from "@/shared/lib/workoutWins";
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
  /** Cada ejercicio hecho, con su mejor peso (o repeticiones) y sus series. */
  lines?: Array<{ text: string; detail: string; sets: number }>;
  record?: { name: string; value: string | null } | null;
  /** Lo conseguido en este entreno; mientras se calcula o sin red, manda `record`. */
  wins?: WorkoutWins | null;
  /** Todo lo que llevas, en una sola tarjeta: la que se gana con 50 entrenos. */
  story?: Stat[];
  /** Los músculos de un grupo de amigos: una tarjeta por lado del cuerpo. */
  group?: GroupSide[];
}

type Stat = { label: string; value: string };
type Line = { text: string; detail: string; sets: number };
export type WorkoutCard =
  | { id: "resumen"; title: string; sub: string; stats: Stat[]; figure: string | null }
  | { id: "record"; name: string; value: string; before?: string; figure: string | null }
  | { id: "nivel"; muscle: string; level: number; back: boolean }
  | { id: "logro"; item: HabitAchievement }
  | { id: "grupo"; title: string; side: GroupSide }
  | { id: "musculos"; title: string; strong: string[]; soft: string[]; lines: Line[]; back: boolean }
  | { id: "volumen"; kg: string; count: number; name: string; image: string }
  | { id: "ejercicios"; title: string; lines: Line[] };

/** Póster de 1080 × 1350 (360 × 450 pt en la app, a ×3). */
const W = 1080, H = 1350;
const u = (pt: number) => pt * 3;

/** Con qué se compara lo levantado. Mismos pesos y textos que `WorkoutCard.equivalence` en la app. */
export const EQUIVALENTS: Array<{ kg: number; one: string; many: string; image: string }> = [
  { kg: 41000, one: "un avión", many: "aviones", image: avion },
  { kg: 12000, one: "un autobús", many: "autobuses", image: autobus },
  { kg: 5000, one: "un camión", many: "camiones", image: camion },
  { kg: 1500, one: "un coche", many: "coches", image: coche },
];
const exerciseCount = (n: number) => `${groupedInt(n)} ${n === 1 ? "ejercicio" : "ejercicios"}`;
/** La cara del cuerpo donde más se ha trabajado (`WorkoutCard.showsBack` en la app). */
const BACK = new Set(["Espalda", "Dorsales", "Trapecios", "Romboides", "Lumbares", "Glúteos", "Abductores", "Isquiotibiales", "Gemelos"]);
const showsBack = (counts: Record<string, number>, muscles: string[]) => muscles.reduce((sum, m) => sum + (BACK.has(m) ? 1 : -1) * (counts[m] || 1), 0) > 0;
/** Una tarjeta por idea: resumen, récord, músculos, con qué se compara lo levantado y ejercicios (`cards` en la app). */
export function workoutCards(p: Props): WorkoutCard[] {
  if (p.group) return p.group.map((side) => ({ id: "grupo", title: p.title, side }));
  if (p.story) return [{ id: "resumen", title: p.title, sub: "Todo lo que llevo", stats: p.story, figure: null }];
  const time = p.durationMs && p.durationMs > 0 ? durationParts(p.durationMs) : null;
  const title = p.title.split(" · ")[0] || "Entreno";
  const counts = p.muscleSetCounts ?? {};
  const order = [...p.muscles].sort((a, b) => (counts[b] ?? 0) - (counts[a] ?? 0));
  const cards: WorkoutCard[] = [{
    id: "resumen", title, sub: exerciseCount(p.exercises),
    stats: [
      ...(time ? [{ label: time.unit === "h" ? (time.value === "1" ? "hora" : "horas") : time.value === "1" ? "minuto" : "minutos", value: time.value }] : []),
      ...(p.volumeKg > 0 ? [{ label: "kg levantados", value: groupedInt(p.volumeKg) }] : []),
      { label: p.sets === 1 ? "serie" : "series", value: groupedInt(p.sets) },
    ],
    figure: (p.lines ?? []).map((l) => figureImage(l.text, false, true)).find(Boolean) ?? null,
  }];
  // Lo que has conseguido va justo después del resumen: récords, músculos que suben y logros.
  const records = p.wins ? p.wins.records : p.record?.value ? [{ name: p.record.name, value: p.record.value, before: undefined }] : [];
  for (const { name, value, before } of records) cards.push({ id: "record", name, value, before, figure: figureImage(name, false, true) });
  for (const { muscle, level } of p.wins?.levels ?? []) cards.push({ id: "nivel", muscle, level, back: BACK.has(muscle) });
  for (const item of p.wins?.achievements ?? []) cards.push({ id: "logro", item });
  if (order.length) cards.push({ id: "musculos", title, lines: p.lines ?? [], back: showsBack(counts, order), strong: order.filter((m) => (counts[m] ?? 0) >= 3), soft: order.filter((m) => (counts[m] ?? 0) < 3) });
  const like = EQUIVALENTS.find((e) => p.volumeKg >= e.kg);
  if (like) { const count = Math.floor(p.volumeKg / like.kg); cards.push({ id: "volumen", kg: `${groupedInt(p.volumeKg)} kg`, count, name: count > 1 ? like.many : like.one.split(" ")[1], image: like.image }); }
  if (p.lines?.length) cards.push({ id: "ejercicios", title, lines: p.lines });
  return cards;
}

type Art = Record<string, HTMLImageElement | HTMLCanvasElement | null>;
/** El mismo tono que las figuras en pantalla (`img[src*="/figuras/"]`), píxel a píxel: Safari no dibuja con `ctx.filter`. */
function figureTone(img: HTMLImageElement): HTMLCanvasElement {
  const canvas = document.createElement("canvas");
  canvas.width = img.naturalWidth; canvas.height = img.naturalHeight;
  const ctx = canvas.getContext("2d");
  if (!ctx) return canvas;
  ctx.drawImage(img, 0, 0);
  const pixels = ctx.getImageData(0, 0, canvas.width, canvas.height), d = pixels.data;
  const c = Math.cos((38 * Math.PI) / 180), n = Math.sin((38 * Math.PI) / 180), k = 0.62;
  for (let i = 0; i < d.length; i += 4) {
    const r = d[i], g = d[i + 1], b = d[i + 2];
    const hr = (0.213 + c * 0.787 - n * 0.213) * r + (0.715 - c * 0.715 - n * 0.715) * g + (0.072 - c * 0.072 + n * 0.928) * b;
    const hg = (0.213 - c * 0.213 + n * 0.143) * r + (0.715 + c * 0.285 + n * 0.14) * g + (0.072 - c * 0.072 - n * 0.283) * b;
    const hb = (0.213 - c * 0.213 - n * 0.787) * r + (0.715 - c * 0.715 + n * 0.715) * g + (0.072 + c * 0.928 + n * 0.072) * b;
    const grey = 0.213 * hr + 0.715 * hg + 0.072 * hb;
    d[i] = grey + (hr - grey) * k; d[i + 1] = grey + (hg - grey) * k; d[i + 2] = grey + (hb - grey) * k;
  }
  ctx.putImageData(pixels, 0, 0);
  return canvas;
}
/** Lo que hay que tener cargado antes de dibujar: la letra, las figuras y los vehículos. */
async function loadArt(card: WorkoutCard, light: boolean): Promise<Art> {
  const urls = card.id === "resumen" || card.id === "record" ? [card.figure ?? pantherWin] : card.id === "volumen" ? [card.image]
    : card.id === "ejercicios" ? card.lines.slice(0, 6).map((l) => figureImage(l.text, true, false)).filter((x): x is string => !!x) : [];
  const [images] = await Promise.all([Promise.all(urls.map((url) => loadStoryImage(url))), loadStoryFonts()]);
  return Object.fromEntries(urls.map((url, i) => { const img = images[i]; return [url, img && isFigure(url) ? figureTone(img) : img]; }));
}

/** Dibuja una tarjeta, igual que `WorkoutCard` en la app: mismo fondo y misma plantilla en todas. */
export function drawWorkoutCard(ctx: CanvasRenderingContext2D, card: WorkoutCard, art: Art = {}, light = false) {
  const rgb = light ? "22,20,16" : "250,246,238", ink = `rgb(${rgb})`, soft = `rgba(${rgb},0.6)`, accent = light ? ACCENT.light : ACCENT.dark, worked = accent;
  const pad = u(26), inner = W - pad * 2, mid = W / 2;
  ctx.fillStyle = light ? CARD_CANVAS.light : CARD_CANVAS.dark; ctx.fillRect(0, 0, W, H);
  // Una luz tenue detrás, la misma en todas: despega las figuras oscuras del fondo.
  const glow = ctx.createRadialGradient(mid, u(196), 0, mid, u(196), u(190));
  glow.addColorStop(0, light ? "rgba(255,255,255,0.9)" : "rgba(255,255,255,0.13)"); glow.addColorStop(1, "rgba(255,255,255,0)");
  ctx.fillStyle = glow; ctx.fillRect(0, 0, W, H);

  /** Texto que cabe: baja de tamaño hasta el 60 % y, si aun así no entra, se corta con puntos. */
  const text = (value: string, x: number, y: number, size: number, weight: number, color: string, align: CanvasTextAlign = "left", max = inner, shrink = true) => {
    const at = (pt: number) => { ctx.font = `${weight} ${u(pt)}px ${STORY_FONT}`; return ctx.measureText(value).width; };
    const wide = at(size);
    if (shrink && wide > max) at(Math.max(size * 0.6, (size * max) / wide));
    let shown = value;
    while (ctx.measureText(shown).width > max && shown.length > 4) shown = `${shown.slice(0, -2).trimEnd()}…`;
    ctx.fillStyle = color; ctx.textAlign = align; ctx.textBaseline = "middle"; ctx.fillText(shown, x, y);
  };
  const image = (img: HTMLImageElement | HTMLCanvasElement | null | undefined, cx: number, cy: number, width: number, height: number) => {
    if (!img) return;
    const iw = "naturalWidth" in img ? img.naturalWidth : img.width, ih = "naturalHeight" in img ? img.naturalHeight : img.height;
    const k = Math.min(height / ih, width / iw), w = iw * k, h = ih * k;
    ctx.imageSmoothingQuality = "high"; ctx.drawImage(img, cx - w / 2, cy - h / 2, w, h);
  };
  const header = (title: string, sub: string) => { text(title, mid, u(46), 28, 700, ink, "center"); text(sub, mid, u(73), 15, 500, soft, "center"); };
  const big = (value: string) => text(value, mid, u(344), 54, 800, accent, "center");

  if (card.id === "resumen") {
    header(card.title, card.sub);
    image(art[card.figure ?? pantherWin], mid, u(198), u(270), u(206));
    const col = inner / card.stats.length;
    card.stats.forEach((stat, i) => {
      const x = pad + col * (i + 0.5);
      text(stat.value, x, u(340), 34, 800, stat.label === "kg levantados" ? accent : ink, "center", col - u(6));
      text(stat.label, x, u(366), 13, 500, soft, "center", col);
    });
  } else if (card.id === "record") {
    header(card.name, card.before ? `Nuevo récord · antes, ${card.before}` : "Nuevo récord");
    image(art[card.figure ?? pantherWin], mid, u(198), u(270), u(206));
    big(card.value);
  } else if (card.id === "nivel") {
    header(card.muscle, "Sube de nivel");
    const k = u(226) / 200, zones = regionMuscles([card.muscle]);
    ctx.save(); ctx.translate(mid - 50 * k, u(204) - 100 * k); ctx.scale(k, k);
    for (const region of bodyRegions(card.back ? "back" : "front")) {
      const lit = zones.has(region.muscle);
      ctx.fillStyle = lit ? accent : ink; ctx.globalAlpha = lit ? 1 : light ? 0.16 : 0.24;
      region.paths.forEach((d) => ctx.fill(new Path2D(d)));
    }
    ctx.restore();
    big(RANK_NAMES[card.level]);
  } else if (card.id === "logro") {
    header(card.item.title, card.item.badge ? "Reto conseguido" : "Logro conseguido");
    // La misma medalla que en Progreso (`MedalArt`), grande.
    const k = u(214) / 96;
    ctx.save(); ctx.translate(mid - 48 * k, u(206) - 48 * k); ctx.scale(k, k);
    ctx.fillStyle = "#8b8370"; ctx.fill(new Path2D("M22 2H41L57 34L41 42Z"));
    ctx.fillStyle = "#a89f8a"; ctx.fill(new Path2D("M74 2H55L39 34L55 42Z"));
    ctx.fillStyle = accent; ctx.beginPath(); ctx.arc(48, 61, 33, 0, Math.PI * 2); ctx.fill();
    ctx.strokeStyle = "rgba(0,0,0,0.25)"; ctx.lineWidth = 1.5; ctx.beginPath(); ctx.arc(48, 61, 27.5, 0, Math.PI * 2); ctx.stroke();
    ctx.restore();
    text(achievementBadge(card.item), mid, u(206) + 13 * k, 58, 700, "#171611", "center", 46 * k);
    text(card.item.detail, mid, u(348), 22, 700, ink, "center");
  } else if (card.id === "grupo") {
    const { people, verdict, back } = card.side, anyWin = people.some((p) => p.wins.length > 0);
    header(verdict, card.title);
    // Una silueta por persona, de la que más gana a la que menos, con el color de su nivel en cada músculo.
    const cell = inner / people.length, tall = Math.min(u(166), cell / 0.53), k = tall / 200, middle = u(176), under = middle + tall / 2;
    people.forEach((person, i) => {
      const x = pad + cell * (i + 0.5), owner = regionMuscles(Object.keys(person.ranks).sort((a, b) => person.ranks[b] - person.ranks[a])), max = cell - u(6);
      ctx.save(); ctx.translate(x - 50 * k, middle - 100 * k); ctx.scale(k, k);
      for (const region of bodyRegions(back ? "back" : "front")) {
        const muscle = owner.get(region.muscle);
        ctx.fillStyle = muscle ? RANK_COLORS[person.ranks[muscle]] : ink; ctx.globalAlpha = muscle ? 1 : light ? 0.16 : 0.24;
        region.paths.forEach((d) => ctx.fill(new Path2D(d)));
      }
      ctx.restore();
      text(person.name, x, under + u(15), 18, 800, ink, "center", max);
      if (!anyWin) return;
      text(person.wins.length ? "Gana en" : "Aún ninguno", x, under + u(33), 11, 500, soft, "center", max);
      winLines(person.wins).forEach((line, n) => text(line, x, under + u(49 + n * 15), 13, 700, accent, "center", max));
    });
    // Los colores, en una barra de menos a más con su nombre dentro.
    const part = inner / RANK_NAMES.length, y = u(368), high = u(20);
    ctx.save(); ctx.beginPath(); ctx.roundRect(pad, y, inner, high, u(6)); ctx.clip();
    RANK_NAMES.forEach((name, i) => {
      ctx.fillStyle = RANK_COLORS[i]; ctx.fillRect(pad + part * i, y, part + 1, high);
      text(name, pad + part * (i + 0.5), y + high / 2, 11, 700, i === 2 ? "#FAF6EE" : "#171611", "center", part - u(6));
    });
    ctx.restore();
  } else if (card.id === "musculos") {
    header(card.title, "Músculos trabajados");
    // Como Hevy: los ejercicios a la izquierda y el cuerpo, grande, a la derecha.
    const k = u(292) / 200, owner = regionMuscles([...card.strong, ...card.soft]);
    ctx.save(); ctx.translate(u(268) - 50 * k, u(238) - 100 * k); ctx.scale(k, k);
    for (const region of bodyRegions(card.back ? "back" : "front")) {
      const muscle = owner.get(region.muscle);
      ctx.fillStyle = muscle ? worked : ink;
      ctx.globalAlpha = muscle ? (card.strong.includes(muscle) ? 1 : 0.55) : light ? 0.16 : 0.24;
      region.paths.forEach((d) => ctx.fill(new Path2D(d)));
    }
    ctx.restore();
    const rows = card.lines.slice(0, 6), step = u(46), top = u(238) - (rows.length * step) / 2 + step / 2;
    rows.forEach((line, i) => {
      const y = top + i * step, x = pad + u(32), max = u(126);
      text(`${line.sets}×`, pad, y, 17, 800, accent);
      // El nombre, en una o dos líneas.
      ctx.font = `600 ${u(14)}px ${STORY_FONT}`;
      const words = line.text.split(" "); let first = words.shift() ?? "";
      while (words.length && ctx.measureText(`${first} ${words[0]}`).width <= max) first += ` ${words.shift()}`;
      if (!words.length) text(first, x, y, 14, 600, ink, "left", max, false);
      else { text(first, x, y - u(8.5), 14, 600, ink, "left", max, false); text(words.join(" "), x, y + u(8.5), 14, 600, ink, "left", max, false); }
    });
  } else if (card.id === "volumen") {
    header("Has levantado", card.kg);
    // Uno por cada uno, hasta seis.
    const shown = Math.min(card.count, 6), cols = shown === 1 ? 1 : shown <= 4 ? 2 : 3, rows = Math.ceil(shown / cols);
    const cell = inner / cols, line = shown === 1 ? u(190) : cell * 0.52;
    for (let i = 0; i < shown; i++) {
      const row = Math.floor(i / cols), inRow = row === rows - 1 ? shown - cols * (rows - 1) : cols;
      image(art[card.image], mid + ((i % cols) - (inRow - 1) / 2) * cell, u(200) + (row - (rows - 1) / 2) * line, cell * 0.92, u(150));
    }
    big(`${card.count} ${card.name}`);
  } else {
    header(card.title, exerciseCount(card.lines.length));
    card.lines.slice(0, 6).forEach((line, i) => {
      const y = u(118) + i * u(46), url = figureImage(line.text, true, false);
      ctx.beginPath(); ctx.arc(pad + u(18), y, u(18), 0, Math.PI * 2); ctx.fillStyle = light ? "#fff" : "#eee6d8"; ctx.fill();
      const img = url ? art[url] : null;
      if (img) { ctx.save(); ctx.clip(); image(img, pad + u(18), y, u(34), u(34)); ctx.restore(); }
      else text(line.text.slice(0, 1), pad + u(18), y, 15, 700, "rgba(0,0,0,0.55)", "center");
      ctx.font = `700 ${u(16)}px ${STORY_FONT}`;
      const right = ctx.measureText(line.detail).width;
      text(line.detail, W - pad, y, 16, 700, ink, "right");
      text(line.text, pad + u(47), y - u(8), 15, 600, ink, "left", inner - u(57) - right, false);
      text(`${line.sets} ${line.sets === 1 ? "serie" : "series"}`, pad + u(47), y + u(10), 12, 500, soft);
    });
  }

  const foot = H - u(34);
  drawBrandA(ctx, pad, foot - u(11), u(22), accent);
  text("Autopilot", pad + u(29), foot, 16, 700, ink);
  text(STORY_URL, W - pad, foot, 12, 500, soft, "right");
}

export async function renderCard(card: WorkoutCard, light = false): Promise<Blob> {
  const art = await loadArt(card, light);
  const canvas = document.createElement("canvas");
  canvas.width = W; canvas.height = H;
  const ctx = canvas.getContext("2d");
  if (!ctx) throw new Error("canvas unavailable");
  drawWorkoutCard(ctx, card, art, light);
  return exportStory(canvas);
}

function CardPreview({ card, light, label }: { card: WorkoutCard; light: boolean; label: string }) {
  const ref = useRef<HTMLCanvasElement>(null);
  useEffect(() => {
    let active = true;
    void loadArt(card, light).then((art) => { const ctx = ref.current?.getContext?.("2d"); if (active && ctx) drawWorkoutCard(ctx, card, art, light); });
    return () => { active = false; };
  }, [card, light]);
  return <canvas ref={ref} width={W} height={H} role="img" aria-label={label} className="aspect-[4/5] w-full rounded-[28px] border-[0.5px] border-foreground/10" />;
}

const NAMES: Record<WorkoutCard["id"], string> = { resumen: "Resumen", musculos: "Músculos", volumen: "Volumen", ejercicios: "Ejercicios", record: "Récord", nivel: "Nivel", logro: "Logro", grupo: "Grupo" };
/** Puede haber varios récords o logros: cada tarjeta, con su nombre propio. */
const cardKey = (c: WorkoutCard) => (c.id === "record" ? `record-${c.name}` : c.id === "nivel" ? `nivel-${c.muscle}` : c.id === "logro" ? `logro-${c.item.id}` : c.id === "grupo" ? `grupo-${c.side.back ? "detras" : "delante"}` : c.id);

/** Al terminar: las tarjetas se deslizan y se comparten. Nada más (`WorkoutCardsView` en la app). */
export function WorkoutStoryShare(props: Props) {
  const key = JSON.stringify(props);
  const cards = useMemo(() => {
    const all = workoutCards(JSON.parse(key) as Props);
    return props.variant ? all.filter((c) => c.id === props.variant) : all;
  }, [key, props.variant]);
  const [index, setIndex] = useState(0);
  const [seen, setSeen] = useState(false);
  // La tarjeta sale en claro u oscuro según el modo de la app.
  const light = useLightMedia().light;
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
      const blob = await renderCard(card, light);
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
      {!props.story && !props.group && !props.variant && <MedalReveal items={seen ? [] : props.wins?.achievements ?? []} onDone={() => setSeen(true)} />}
      {!props.variant && (
        <>
          <div ref={scroller} onScroll={(e) => { const el = e.currentTarget; if (el.clientWidth) setIndex(Math.min(cards.length - 1, Math.max(0, Math.round(el.scrollLeft / el.clientWidth)))); }}
            className="mx-auto flex w-full max-w-[420px] snap-x snap-mandatory overflow-x-auto overscroll-x-contain [scrollbar-width:none] [&::-webkit-scrollbar]:hidden">
            {cards.map((c) => <div key={cardKey(c)} className="w-full min-w-full shrink-0 snap-start snap-always px-1"><CardPreview card={c} light={light} label={`Tarjeta ${NAMES[c.id]}`} /></div>)}
          </div>
          {cards.length > 1 && <div className="flex justify-center gap-[7px]" role="group" aria-label={`Tarjeta ${index + 1} de ${cards.length}`}>
            {cards.map((c, i) => (
              <button key={cardKey(c)} type="button" aria-label={`Ver ${NAMES[c.id].toLowerCase()}`} aria-current={i === index || undefined} onClick={() => { void hapticSelection(); goTo(i); }}
                className={cn("relative h-[7px] w-[7px] rounded-full before:absolute before:-inset-x-1 before:-inset-y-4 before:content-['']", i === index ? "bg-foreground" : "bg-foreground/20")} />
            ))}
          </div>}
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
      {/* Al grupo va el carrusel entero, en un mensaje que se desliza. */}
      <SendToGroup make={async () => { const made: Blob[] = []; for (const c of props.variant ? [card] : cards) made.push(await renderCard(c, light)); return made; }} />
    </div>
  );
}
