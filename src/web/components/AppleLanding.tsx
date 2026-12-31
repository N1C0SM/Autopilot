import { useEffect, useState, type ReactNode } from "react";
import { CircleHelp, ChevronDown, ChevronRight, Check, Flame, Info, MoreHorizontal, Plus } from "lucide-react";
import { ProgressIcon, ProgressIconFill, StrengthIcon, TodayIcon, TodayIconFill } from "@/app/components/mobile/tabIcons";
import { MuscleMapFigure } from "@/app/components/dashboard/MuscleMapFigure";
import { MedalArt, PlateArt } from "@/app/components/habit/ProgressArt";
import { ACHIEVEMENTS } from "@/shared/lib/habit";
import { RANK_COLORS } from "@/shared/lib/muscleRanks";
import { AppLink } from "@/shared/ui/AppLink";
import { track } from "@/shared/lib/analytics";
import { hapticTap } from "@/shared/lib/native";
import AppStoreBadges from "@/web/components/AppStoreBadges";
import { usePlanAvailability } from "@/shared/lib/planCatalog";

/*
 * La portada pública se viste como la app (31-12-2026): bloques de blanco roto con nuestras figuras en grande, como las
 * portadas de las sesiones, y bloques de carbón con las pantallas de verdad. Nada de fotos de archivo, ni iconos sueltos.
 * Lo que se recuerda es la serie de arriba: se marca de verdad y empieza el descanso, igual que en el gimnasio.
 */

/** Los colores de la app en oscuro: oliva para el progreso, naranja solo para la racha y blanco roto detrás de cada figura. */
const OLIVE = "#A7B573";
const STREAK = "#FF943D";
const figureTile = "bg-[#EEE6D8]";
const paper = "bg-[#EEE6D8] text-[#13120F]";
const title = "text-[clamp(38px,5vw,64px)] font-semibold leading-[1.04] tracking-[-0.035em] text-balance";
const cta = (source: string) => () => { void hapticTap(); track("cta_click", { cta: "free_signup", source }); };
/** El botón de la app: tinta sobre blanco roto. */
export const inkButton = "inline-flex h-[52px] items-center justify-center rounded-[14px] bg-[#13120F] px-8 text-[17px] font-semibold text-[#F6F2E9] transition-[opacity,transform] hover:opacity-85 active:scale-[0.98] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#13120F] focus-visible:ring-offset-2 focus-visible:ring-offset-[#EEE6D8]";

// ─── iPhone ──────────────────────────────────────────────────────────────────

function IPhone({ children, className = "", label, time = "" }: { children: ReactNode; className?: string; label: string; /** Vacía en la pantalla de bloqueo: allí la hora ya va en grande. */ time?: string }) {
  return (
    <div role="img" aria-label={label} className={`on-dark relative aspect-[9/19.5] rounded-[3.4rem] bg-[#1d1c19] p-[0.55rem] shadow-[0_0_0_1px_rgba(255,255,255,0.08),inset_0_0_0_1px_rgba(255,255,255,0.06)] ${className}`}>
      <div className="relative flex h-full flex-col overflow-hidden rounded-[2.9rem] bg-[#13120F] text-white">
        <div aria-hidden className="absolute left-1/2 top-[0.7rem] z-20 h-[1.6rem] w-[5.6rem] -translate-x-1/2 rounded-full bg-black" />
        <div aria-hidden className="flex shrink-0 items-center justify-between px-7 pb-1 pt-[0.95rem] text-[12px] font-semibold">
          <span>{time}</span>
          <span className="flex items-center gap-1">
            <svg viewBox="0 0 16 12" className="h-[9px] w-3 fill-current"><rect x="0" y="7" width="3" height="5" rx="0.5" /><rect x="4.5" y="5" width="3" height="7" rx="0.5" /><rect x="9" y="2.5" width="3" height="9.5" rx="0.5" /><rect x="13" y="0" width="3" height="12" rx="0.5" /></svg>
            <svg viewBox="0 0 24 12" className="h-[9px] w-5"><rect x="0.5" y="0.5" width="20" height="11" rx="3" fill="none" stroke="currentColor" strokeOpacity="0.4" /><rect x="2" y="2" width="15" height="8" rx="1.5" fill="currentColor" /></svg>
          </span>
        </div>
        <div className="relative min-h-0 flex-1 overflow-hidden px-3.5 pb-20">{children}</div>
        <span aria-hidden className="absolute bottom-[0.45rem] left-1/2 z-20 h-[4px] w-[34%] -translate-x-1/2 rounded-full bg-white/60" />
      </div>
    </div>
  );
}

function TabBar({ active }: { active: "hoy" | "progreso" }) {
  const tabs = [
    { id: "hoy", label: "Hoy", Icon: active === "hoy" ? TodayIconFill : TodayIcon },
    { id: "entreno", label: "Entreno", Icon: StrengthIcon },
    { id: "progreso", label: "Progreso", Icon: active === "progreso" ? ProgressIconFill : ProgressIcon },
  ];
  // La burbuja de la app: flotante, con su lente en la pestaña elegida, y el contenido que se apaga antes de llegar.
  return (
    <>
      <div aria-hidden className="absolute inset-x-0 bottom-0 h-24 bg-gradient-to-t from-[#13120F] via-[#13120F]/90 to-transparent" />
      <div aria-hidden className="absolute bottom-[1.1rem] left-1/2 z-10 flex h-[2.9rem] w-[11.5rem] -translate-x-1/2 items-stretch rounded-full border border-white/10 bg-[#24231F] p-[3px]">
        {tabs.map(({ id, label, Icon }) => (
          <span key={id} className={`flex flex-1 flex-col items-center justify-center gap-0.5 rounded-full text-[8.5px] font-medium ${id === active ? "bg-white/[0.09]" : ""}`} style={{ color: id === active ? OLIVE : "#F6F2E9" }}>
            <Icon className="h-[16px] w-[16px]" />{label}
          </span>
        ))}
      </div>
    </>
  );
}

const card = "rounded-[1.35rem] bg-[#1F1E1A]";

/** Proteína, hidratos y grasas, con los colores de la app. */
const MACROS = [
  { name: "Proteína", grams: 156, color: "#F6F2E9", from: 0, share: 0.25 },
  { name: "Hidratos", grams: 313, color: OLIVE, from: 0.25, share: 0.5 },
  { name: "Grasas", grams: 69, color: "#8B7E69", from: 0.75, share: 0.25 },
];

function HoyScreen() {
  const week = [["L", 5, 2], ["M", 6, 1], ["X", 7, 0], ["J", 8, 0], ["V", 9, 0], ["S", 10, 0], ["D", 11, 0]] as const;
  return (
    <>
      <div className="flex items-center justify-end gap-3 pt-1">
        <span className="flex items-center gap-1 text-[13px] font-bold"><Flame className="h-3.5 w-3.5 fill-current" style={{ color: STREAK }} />8</span>
        <CircleHelp className="h-4 w-4" strokeWidth={1.6} />
      </div>
      <p className="mt-1 text-[10.5px] text-white/55">Martes, 6 de octubre</p>
      <p className="text-[22px] font-bold leading-tight">Hoy</p>
      <div className="mt-3 grid grid-cols-7 text-center">
        {week.map(([letter, day, state]) => (
          <span key={letter} className="flex flex-col items-center gap-0.5 rounded-[0.6rem] py-1 text-[9px] text-white/55" style={state === 1 ? { background: "#262520", boxShadow: "inset 0 0.5px 0 rgba(255,255,255,0.14)", color: "#F6F2E9" } : undefined}>{letter}
            <span className={`mt-0.5 flex h-6 w-6 items-center justify-center rounded-full text-[11px] font-semibold ${state === 0 ? "text-white/60" : state === 2 ? "text-[#13120F]" : "text-white"}`} style={state === 0 ? undefined : state === 2 ? { background: OLIVE } : { boxShadow: `inset 0 0 0 1.5px ${OLIVE}` }}>{day}</span>
          </span>
        ))}
      </div>
      <div className={`mt-3 rounded-[1.1rem] ${figureTile} p-3 text-[#13120F]`}>
        <div className="grid h-[7.4rem] grid-cols-[1fr_1.15fr] items-end gap-1">
          <p className="pb-0.5"><span className="block text-[22px] font-bold leading-tight">Push</span><span className="mt-0.5 block text-[10.5px] leading-[1.3] text-[#13120F]/75">Pecho y tríceps · 40{"\u00a0"}min</span></p>
          <img src="/figuras/poster/press-banca.webp" alt="" className="h-full w-full object-contain" />
        </div>
        <span className="mt-2.5 flex h-9 items-center justify-center rounded-[0.8rem] bg-[#13120F] text-[12px] font-semibold text-[#F6F2E9]">Empezar</span>
      </div>
      <div className={`mt-2.5 ${card} p-3`}>
        <p className="flex items-center justify-between text-[11px] font-semibold">Nutrición<span className="font-normal text-white/55">2 de 4 comidas</span></p>
        <div className="mt-2.5 flex items-center gap-4">
          <span className="relative flex h-[4.6rem] w-[4.6rem] shrink-0 items-center justify-center">
            <svg viewBox="0 0 40 40" className="absolute inset-0 -rotate-90" fill="none" strokeWidth="3.4" strokeLinecap="round">
              {MACROS.map(({ name, color, from, share }) => <circle key={name} cx="20" cy="20" r="17.5" pathLength={1} stroke={color} strokeDasharray={`${share - 0.055} 1`} strokeDashoffset={-(from + 0.027)} />)}
            </svg>
            <span className="text-center text-[13px] font-bold leading-none tabular-nums">2.496<span className="block pt-0.5 text-[7.5px] font-normal text-white/55">kcal</span></span>
          </span>
          <div className="flex-1 space-y-1.5 text-[10px]">
            {MACROS.map(({ name, grams, color }) => <p key={name} className="flex items-center gap-1.5"><i className="h-1.5 w-1.5 rounded-full" style={{ background: color }} />{name}<span className="ml-auto font-semibold tabular-nums">{grams} g</span></p>)}
          </div>
        </div>
      </div>
      <p className={`mt-2.5 ${card} p-3 pb-10 text-[11px] font-semibold`}>Escáner</p>
      <TabBar active="hoy" />
    </>
  );
}

function WorkoutScreen() {
  const sets = [["60", "10", true], ["62,5", "8", true], ["62,5", "8", false]] as const;
  const grid = "grid grid-cols-[1.6rem_1fr_1fr_1.8rem] items-center gap-1.5 px-1.5 text-center";
  return (
    <>
      <div className="flex items-center gap-2 pt-1">
        <span className="flex h-6 w-6 items-center justify-center rounded-full bg-[#1F1E1A]"><ChevronDown className="h-3.5 w-3.5" /></span>
        <span className="text-[12px] font-semibold tabular-nums">24:18</span>
        <span className="ml-auto rounded-[0.6rem] bg-[#F6F2E9] px-3 py-1 text-[10px] font-semibold text-[#13120F]">Finalizar</span>
      </div>
      <div className="mt-3 flex gap-1.5">
        {["press-banca", "press-inclinado-mancuernas", "extension-triceps-polea"].map((figure, i) => (
          <span key={figure} className={`h-[2.6rem] w-[2.6rem] rounded-[0.65rem] p-0.5 ${figureTile}`} style={i === 0 ? { boxShadow: "0 0 0 1.5px #13120F, 0 0 0 3px #F6F2E9" } : undefined}><img src={`/figuras/poster/${figure}.webp`} alt="" className="h-full w-full object-contain" /></span>
        ))}
        <span className="flex h-[2.6rem] w-[2.6rem] items-center justify-center rounded-[0.65rem] bg-[#1F1E1A] text-white/60"><Plus className="h-3.5 w-3.5" /></span>
      </div>
      {/* La figura de la app: grafito con el músculo en oliva, sobre blanco roto. */}
      <div className={`relative mt-2.5 flex h-[7rem] items-center justify-center rounded-[0.95rem] ${figureTile} p-1.5`}>
        <img src="/figuras/poster/press-banca.webp" alt="" loading="lazy" decoding="async" className="h-full w-full object-contain" />
        <Info className="absolute right-2 top-2 h-3.5 w-3.5 text-[#13120F]/70" strokeWidth={1.6} />
      </div>
      <p className="mt-3 flex items-center justify-between text-[15px] font-bold leading-tight">Press banca<MoreHorizontal className="h-4 w-4" /></p>
      <p className="text-[10px] text-white/55">3 series · 8–10 reps · 90 s</p>
      <div className={`${grid} mt-2 pb-1 text-[8.5px] text-white/55`}><span>Serie</span><span>kg</span><span>Reps</span><span /></div>
      <div className="text-[12.5px] font-semibold tabular-nums">
        {sets.map(([kg, reps, done], i) => (
          <div key={i} className={`${grid} h-[2.1rem] ${done ? "bg-[#2A301D]" : ""} ${i === 0 ? "rounded-t-[0.65rem]" : ""} ${i === 1 ? "rounded-b-[0.65rem]" : ""}`}>
            <span className="text-[10.5px] text-white/60">{i + 1}</span><span>{kg}</span><span>{reps}</span>
            <span className="flex h-5 w-5 items-center justify-center justify-self-center rounded-[0.35rem]" style={done ? { background: OLIVE, color: "#13120F" } : { background: "#31302B", color: "rgba(255,255,255,0.6)" }}><Check className="h-3 w-3" strokeWidth={3} /></span>
          </div>
        ))}
      </div>
      <div className="absolute inset-x-3 bottom-5 flex h-[3rem] items-center gap-3 rounded-[0.95rem] bg-[#31302B] px-3.5">
        <p className="flex-1 text-[8.5px] text-white/60">Descanso<span className="block text-[15px] font-bold leading-none tabular-nums text-white">01:24</span></p>
        <span className="text-[9.5px] text-white/60">−15 s</span><span className="text-[9.5px] text-white/60">+15 s</span><span className="text-[11px] font-semibold">Saltar</span>
      </div>
    </>
  );
}

/** Niveles de ejemplo de cada músculo. */
const RANKS: Record<string, number> = { Pecho: 3, Hombros: 2, Bíceps: 2, Tríceps: 3, Core: 1, Espalda: 3, Piernas: 2, Glúteos: 2, Gemelos: 1, Trapecios: 2, Antebrazos: 1, Lumbares: 1 };
const medal = ACHIEVEMENTS.find((item) => item.kind === "volume") ?? ACHIEVEMENTS[0];

function ProgressScreen() {
  return (
    <>
      <div className="pt-1"><p className="text-[26px] font-bold leading-tight">Progreso</p></div>
      <div className="mt-2 flex rounded-full bg-[#1F1E1A] p-1 text-[10px] font-semibold">
        <span className="flex-1 rounded-full py-1.5 text-center" style={{ background: "#5E5C54", color: "#F6F2E9" }}>Fuerza</span>
        <span className="flex-1 py-1.5 text-center text-white/60">Cuerpo</span>
      </div>
      <div className={`mt-2.5 ${card} p-3`}>
        <p className="flex items-center justify-between text-[11px] font-semibold">Músculos<ChevronRight className="h-3 w-3 text-white/50" /></p>
        <div className="mt-2 flex items-center gap-1.5">
          {(["front", "back"] as const).map((side) => (
            <span key={side} className="flex h-[7.9rem] shrink-0 [&_svg]:h-full [&_svg]:w-auto"><MuscleMapFigure side={side} muscles={Object.keys(RANKS).sort((a, b) => RANKS[b] - RANKS[a])} intensityFor={(muscle) => RANK_COLORS[RANKS[muscle] ?? 0]} /></span>
          ))}
          <p className="min-w-0 flex-1 pl-0.5 text-[8px] leading-[1.35] text-white/55">
            <span className="block text-[13px] font-bold text-white">Oro</span>
            <span className="mb-2.5 mt-1 flex max-w-14 gap-[2px]">{[0, 1, 2, 3, 4].map((i) => <i key={i} className="h-1 flex-1 rounded-full" style={{ background: i < 3 ? RANK_COLORS[2] : "rgba(255,255,255,0.14)" }} />)}</span>
            Lo más fuerte<span className="mb-1.5 block text-[10px] font-semibold text-white">Pecho</span>
            Por mejorar<span className="block text-[10px] font-semibold text-white">Core</span>
          </p>
        </div>
      </div>
      <div className="mt-2.5 grid grid-cols-2 gap-2.5">
        <div className={`${card} p-3`}><p className="text-[9.5px] text-white/55">Mejores marcas</p><PlateArt value="100" unit="kg" className="mx-auto my-2 h-[4.4rem] w-[4.4rem]" /><p className="text-[11px] font-semibold">100 kg × 5</p><p className="text-[9px] text-white/55">Press banca</p></div>
        <div className={`${card} p-3`}><p className="text-[9.5px] text-white/55">Logros</p><MedalArt item={medal} progress={1} className="mx-auto my-2 h-[4.4rem] w-[4.4rem]" /><p className="text-[11px] font-semibold">6 <span className="font-normal text-white/55">de {ACHIEVEMENTS.length}</span></p><p className="truncate text-[9px] text-white/55">Siguiente: finde completo</p></div>
      </div>
      <TabBar active="progreso" />
    </>
  );
}

/** Pantalla de bloqueo con el aviso a tu hora y, debajo, la racha: el ciclo entero de un vistazo. */
function StreakScreen() {
  return (
    <>
      <div className="pt-3 text-center"><p className="text-[11px] font-medium text-white/60">Martes, 6 de octubre</p><p className="text-[54px] font-semibold leading-none tracking-[-0.03em]">17:30</p></div>
      <div className="mt-5 flex gap-2.5 rounded-[1.35rem] bg-white/[0.13] p-3">
        <img src="/pwa-192.png?v=ap" alt="" className="h-9 w-9 shrink-0 rounded-[0.6rem]" />
        <div className="min-w-0"><p className="flex justify-between text-[11px] font-semibold"><span>Hoy toca Push</span><span className="font-normal text-white/50">ahora</span></p><p className="mt-0.5 text-[10.5px] leading-[1.35] text-white/80">La última vez, 60 kg × 8 en Press banca. ¿Una más?</p></div>
      </div>
      <div className={`mt-3 ${card} p-4`}>
        <div className="flex items-center justify-between">
          <p><span className="block text-[52px] font-bold leading-none text-[#F8F4EA]">8</span><span className="text-[11px] font-semibold text-white/60">semanas seguidas</span></p>
          <Flame className="h-16 w-16 fill-current" style={{ color: STREAK }} strokeWidth={1.2} />
        </div>
        <div className="mt-4 grid grid-cols-7 gap-1">
          {["L", "M", "X", "J", "V", "S", "D"].map((d, i) => (
            <span key={d} className="flex flex-col items-center gap-1 text-[8.5px] font-semibold text-white/50">{d}
              <span className="flex h-6 w-6 items-center justify-center rounded-full" style={{ background: "rgba(255,255,255,0.08)", boxShadow: i === 1 ? `0 0 0 1.5px ${OLIVE}` : undefined }}>{i === 0 && <Flame className="h-3 w-3 fill-current" style={{ color: STREAK }} />}</span>
            </span>
          ))}
        </div>
      </div>
      <div className={`mt-3 flex items-center gap-2.5 ${card} p-3`}>
        <MedalArt item={medal} progress={1} className="h-9 w-9 shrink-0" /><div><p className="text-[9.5px] text-white/50">Logro desbloqueado</p><p className="text-[12px] font-semibold">Diez toneladas</p></div>
      </div>
    </>
  );
}

// ─── Secciones ───────────────────────────────────────────────────────────────

/** Una figura quieta que se mueve cuando se lo pides: la animación (1,4 MB) solo se descarga entonces. */
function Figure({ slug, moving, className = "", eager = false }: { slug: string; moving: boolean; className?: string; eager?: boolean }) {
  const [ready, setReady] = useState(false);
  useEffect(() => {
    if (!moving) return;
    const image = new Image();
    image.onload = () => setReady(true);
    image.src = `/figuras/${slug}.webp`;
    return () => { image.onload = null; };
  }, [moving, slug]);
  return <img src={`/figuras/${moving && ready ? "" : "poster/"}${slug}.webp`} alt="" draggable={false} decoding="async" loading={eager ? "eager" : "lazy"} fetchPriority={eager ? "high" : undefined} className={`object-contain ${className}`} />;
}

const REST = 90;
const SETS = [["60", "10"], ["62,5", "8"], ["62,5", "8"]] as const;

/** La tabla del entreno, de verdad: marcas la serie, empieza el descanso y, con todas hechas, la carga de la próxima vez. */
function LiveSet() {
  const { plus, plusName } = usePlanAvailability();
  const [done, setDone] = useState([true, true, false]);
  const [rest, setRest] = useState<number | null>(null);
  const all = done.every(Boolean);
  useEffect(() => {
    if (rest === null) return;
    if (rest <= 0) { setRest(null); return; }
    const id = setTimeout(() => setRest(rest - 1), 1000);
    return () => clearTimeout(id);
  }, [rest]);
  const toggle = (index: number) => {
    void hapticTap();
    const next = done.map((value, i) => (i === index ? !value : value));
    setDone(next);
    setRest(next[index] ? REST : null);
    track("cta_click", { cta: "hero_set", source: "hero" });
  };
  const row = "grid grid-cols-[2.5rem_1fr_1fr_3.25rem] items-center text-center";
  return (
    <div className="on-dark w-full max-w-[26rem] overflow-hidden rounded-[24px] bg-[#13120F] p-4 text-[#F6F2E9]">
      <p className="px-1 text-[19px] font-bold">Press banca</p>
      <div className={`${row} mt-2 pb-1 text-[13px] text-white/60`}><span>Serie</span><span>kg</span><span>Reps</span><span /></div>
      <div className="overflow-hidden rounded-[14px] text-[19px] font-semibold tabular-nums">
        {SETS.map(([kg, reps], i) => (
          <div key={i} className={`${row} h-[52px] transition-colors duration-300 ${done[i] ? "bg-[#2A301D]" : ""}`}>
            <span className="text-[15px] text-white/60">{i + 1}</span><span>{kg}</span><span>{reps}</span>
            <button type="button" role="checkbox" aria-checked={done[i]} aria-label={`Serie ${i + 1}: ${kg} kg por ${reps}`} onClick={() => toggle(i)}
              className="flex h-full w-full items-center justify-center focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-[#F6F2E9]">
              <span className="flex h-8 w-8 items-center justify-center rounded-[10px] transition-colors duration-200" style={done[i] ? { background: OLIVE, color: "#13120F" } : { background: "#3B3A34", color: "rgba(255,255,255,0.65)" }}><Check className="h-[18px] w-[18px]" strokeWidth={3} aria-hidden="true" /></span>
            </button>
          </div>
        ))}
      </div>
      <div className="relative mt-2 flex h-[56px] items-center overflow-hidden rounded-[14px] bg-[#1F1E1A] px-4" aria-live="polite">
        {rest !== null && <span aria-hidden="true" className="absolute inset-y-0 left-0 bg-[#31302B] transition-[width] duration-1000 ease-linear motion-reduce:transition-none" style={{ width: `${(rest / REST) * 100}%` }} />}
        <p className="relative flex w-full items-baseline justify-between gap-3 text-[15px]">
          {all
            ? <><span className="font-semibold">La próxima vez, 65 kg</span>{plus && <span className="text-[13px] text-white/60">con {plusName}</span>}</>
            : rest !== null ? <span className="font-semibold">Descansa</span> : <span className="text-white/75">Marca la serie que falta.</span>}
          {rest !== null && <span className="text-[19px] font-bold tabular-nums" aria-hidden="true">{Math.floor(rest / 60)}:{String(rest % 60).padStart(2, "0")}</span>}
        </p>
      </div>
    </div>
  );
}

export function AppleHero() {
  // La figura se mueve cuando la página ya está cargada; nunca con «reducir movimiento» ni con ahorro de datos.
  const [moving, setMoving] = useState(false);
  useEffect(() => {
    const saves = (navigator as Navigator & { connection?: { saveData?: boolean } }).connection?.saveData;
    if (saves || window.matchMedia?.("(prefers-reduced-motion: reduce)").matches) return;
    const id = setTimeout(() => setMoving(true), 1200);
    return () => clearTimeout(id);
  }, []);
  return (
    <section aria-labelledby="hero-t" className={paper}>
      <div className="mx-auto grid max-w-[1240px] gap-x-12 gap-y-10 px-6 pb-14 pt-12 sm:pt-16 lg:min-h-[min(52rem,calc(100svh-4rem))] lg:grid-cols-[1.05fr_1fr] lg:items-center lg:px-10 lg:py-12">
        <div>
          <h1 id="hero-t" className="text-[clamp(46px,7.2vw,96px)] font-semibold leading-[0.98] tracking-[-0.05em]">
            Entrena con plan. <span className="block">Progresa sin pensar.</span>
          </h1>
          <p className="mt-6 max-w-[30rem] text-[19px] leading-[1.45] text-[#13120F]/75 sm:text-[21px]">
            Gimnasio y calistenia en una sola rutina. Autopilot recuerda cada serie y te dice qué toca hoy.
          </p>
          <div className="mt-8 flex flex-wrap items-center gap-x-7 gap-y-3">
            <AppLink to="/signup" onClick={cta("hero")} className={`${inkButton} w-full sm:w-auto`}>Empezar gratis</AppLink>
            <p className="text-[15px] text-[#13120F]/70">Sin tarjeta. El plan Free no caduca.</p>
          </div>
          <AppStoreBadges source="hero" className="mt-5" />
        </div>
        <div className="flex flex-col items-center lg:items-end">
          <Figure slug="press-banca" moving={moving} eager className="h-[min(62vw,25rem)] w-full max-w-[34rem]" />
          <div className="relative z-10 -mt-2 flex w-full justify-center lg:justify-end lg:pr-6"><LiveSet /></div>
        </div>
      </div>
    </section>
  );
}

/** Un entreno de principio a fin: es una secuencia, así que cada móvil lleva su hora. */
const DAY = [
  { time: "17:30", title: "Te avisa a tu hora", text: "Con lo que levantaste la última vez.", label: "Aviso de entreno y racha de ejemplo", locked: true, screen: <StreakScreen /> },
  { time: "17:42", title: "Abres y ya sabes qué toca", text: "Tu sesión, lista. Un botón y a entrenar.", label: "Pantalla Hoy de ejemplo", screen: <HoyScreen /> },
  { time: "18:06", title: "Marcas cada serie", text: "El descanso empieza solo, también en la pantalla de bloqueo.", label: "Pantalla de entreno de ejemplo", screen: <WorkoutScreen /> },
  { time: "18:35", title: "Ves lo que has subido", text: "Cada músculo con su nivel y tus mejores marcas.", label: "Pantalla de progreso de ejemplo", screen: <ProgressScreen /> },
];

export function AppleFeatures() {
  return (
    <section id="producto" aria-labelledby="day-t" className="scroll-mt-16 overflow-hidden bg-[#13120F] py-20 text-white sm:py-28">
      <h2 id="day-t" className={`${title} mx-auto max-w-[1240px] px-6 lg:px-10`}>Una tarde con Autopilot.</h2>
      <ol className="mx-auto mt-10 flex max-w-[1240px] snap-x snap-mandatory scroll-px-6 gap-6 overflow-x-auto px-6 pb-4 [scrollbar-width:none] sm:mt-14 lg:gap-7 lg:px-10 [&::-webkit-scrollbar]:hidden">
        {DAY.map(({ time, title: name, text, label, locked, screen }) => (
          <li key={time} className="w-[17.25rem] shrink-0 snap-start xl:w-auto xl:min-w-0 xl:flex-1">
            <p className="text-[15px] font-semibold tabular-nums" style={{ color: OLIVE }}>{time}</p>
            <h3 className="mt-1 text-[21px] font-semibold leading-tight tracking-[-0.015em]">{name}</h3>
            <p className="mb-6 mt-1.5 min-h-[3rem] text-[16px] leading-[1.45] text-white/65">{text}</p>
            <IPhone label={label} time={locked ? "" : time} className="w-full max-w-[17.25rem]">{screen}</IPhone>
          </li>
        ))}
      </ol>
    </section>
  );
}

const GEAR = [
  { name: "Gimnasio", figures: [["press-banca", "Press banca", "Pecho"], ["jalon-pecho", "Jalón al pecho", "Espalda"], ["prensa", "Prensa", "Piernas"]] },
  { name: "Mancuernas", figures: [["press-horizontal-mancuernas", "Press con mancuernas", "Pecho"], ["peso-muerto-rumano-mancuernas", "Peso muerto rumano", "Femoral"], ["curl-martillo", "Curl martillo", "Bíceps"]] },
  { name: "Poleas", figures: [["remo-unilateral-polea", "Remo a una mano", "Espalda"], ["extension-triceps-polea", "Extensión de tríceps", "Tríceps"], ["aperturas-polea", "Aperturas", "Pecho"]] },
  { name: "Barra y suelo", figures: [["elevaciones-piernas", "Elevación de piernas", "Abdomen"], ["plancha-lateral", "Plancha lateral", "Oblicuos"], ["movilidad-toracica", "Movilidad torácica", "Espalda"]] },
] as const;

/** Las figuras de la app sobre el mismo blanco roto, sin tarjetas. Eliges con qué entrenas y, al tocar una, se mueve. */
export function AppleFigures() {
  const [gear, setGear] = useState(0);
  const [playing, setPlaying] = useState<string | null>(null);
  return (
    <section aria-labelledby="fig-t" className={`${paper} px-6 py-20 sm:py-28 lg:px-10`}>
      <div className="mx-auto max-w-[1160px]">
        <h2 id="fig-t" className={title}>¿Con qué entrenas?</h2>
        <p className="mt-4 max-w-[34rem] text-[19px] leading-[1.45] text-[#13120F]/75">La rutina se hace con lo que tienes. Toca un ejercicio y mira cómo se hace: en oliva, el músculo que trabaja.</p>
        <div role="group" aria-label="Con qué entrenas" className="-mx-6 mt-8 flex gap-2 overflow-x-auto px-6 [scrollbar-width:none] [&::-webkit-scrollbar]:hidden">
          {GEAR.map(({ name }, i) => (
            <button key={name} type="button" aria-pressed={i === gear} onClick={() => { void hapticTap(); setGear(i); setPlaying(null); }}
              className={`h-11 shrink-0 rounded-[14px] px-5 text-[16px] font-semibold transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#13120F] focus-visible:ring-offset-2 focus-visible:ring-offset-[#EEE6D8] ${i === gear ? "bg-[#13120F] text-[#F6F2E9]" : "bg-[#13120F]/[0.08] hover:bg-[#13120F]/[0.14]"}`}>{name}</button>
          ))}
        </div>
        <ul className="mt-6 grid gap-x-8 sm:grid-cols-3 sm:mt-10">
          {GEAR[gear].figures.map(([slug, name, muscle]) => (
            <li key={slug} className="border-t border-[#13120F]/15 first:border-t-0 sm:border-t-0">
              <button type="button" aria-pressed={playing === slug} aria-label={`${name}, ${muscle}. ${playing === slug ? "Parar" : "Ver cómo se hace"}`} onClick={() => { void hapticTap(); setPlaying(playing === slug ? null : slug); }}
                className="flex w-full items-center gap-4 py-3 text-left focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#13120F] sm:block sm:py-0">
                <Figure slug={slug} moving={playing === slug} className="h-32 w-36 shrink-0 sm:h-[17rem] sm:w-full" />
                <span className="block sm:mt-5"><span className="block text-[21px] font-semibold leading-tight tracking-[-0.015em]">{name}</span><span className="mt-0.5 block text-[16px] text-[#13120F]/70">{muscle}</span></span>
              </button>
            </li>
          ))}
        </ul>
      </div>
    </section>
  );
}

/** Lo que calcula por ti, enseñado con sus propias gráficas: la carga que sube, la nota del escáner y el día en calorías. */
export function AppleHighlights() {
  const { plus, plusName } = usePlanAvailability();
  const loads = [["57,5", 52], ["60", 64], ["62,5", 78], ["65", 94]] as const;
  const box = "rounded-[24px] bg-[#1F1E1A] p-6 sm:p-8";
  const paid = plus ? ` Con ${plusName}.` : "";
  return (
    <section aria-labelledby="hl-t" className="bg-[#13120F] px-6 py-20 text-white sm:py-28 lg:px-10">
      <div className="mx-auto max-w-[1160px]">
        <h2 id="hl-t" className={title}>Las cuentas las hace Autopilot.</h2>
        <div className="mt-10 grid gap-4 sm:mt-14 lg:grid-cols-[1.35fr_1fr] lg:grid-rows-2">
          <div className={`${box} flex flex-col lg:row-span-2`}>
            <h3 className="text-[24px] font-semibold tracking-[-0.02em]">Sube cuando toca</h3>
            <p className="mt-2 max-w-[30rem] text-[17px] leading-[1.45] text-white/65">Si completas todas las repeticiones, la próxima vez te propone un poco más.{paid}</p>
            <div role="img" aria-label="Ejemplo en press banca: 57,5, 60, 62,5 y hoy 65 kg" className="mt-10 flex h-64 shrink-0 items-end gap-3 sm:gap-5 lg:mt-auto lg:h-[21rem]">
              {loads.map(([kg, height], i) => (
                <span key={kg} className="flex h-full flex-1 flex-col justify-end text-center">
                  <span className={`mb-2 tabular-nums ${i === 3 ? "text-[24px] font-bold sm:text-[32px]" : "text-[17px] text-white/65"}`}>{kg}</span>
                  <span className="rounded-[12px]" style={{ height: `${height * 0.78}%`, background: i === 3 ? OLIVE : "#34332D" }} />
                  <span className={`mt-2.5 text-[14px] ${i === 3 ? "font-semibold" : "text-white/60"}`}>{["15 sep", "22 sep", "29 sep", "Hoy"][i]}</span>
                </span>
              ))}
            </div>
          </div>
          <div className={`${box} flex items-center gap-6`}>
            <Ring arcs={[{ color: OLIVE, from: 0, share: 0.74 }]}><span className="text-[26px] font-bold tabular-nums">7,4</span></Ring>
            <div><h3 className="text-[22px] font-semibold leading-tight tracking-[-0.02em]">Escáner con una foto</h3><p className="mt-1.5 text-[16px] leading-[1.45] text-white/65">La nota de tu físico y qué mejorar primero.</p></div>
          </div>
          <div className={`${box} flex items-center gap-6`}>
            <Ring arcs={MACROS.map(({ color, from, share }) => ({ color, from: from + 0.027, share: share - 0.055 }))}><span className="text-center text-[21px] font-bold leading-none tabular-nums">2.496<span className="block pt-1 text-[12px] font-normal text-white/60">kcal</span></span></Ring>
            <div><h3 className="text-[22px] font-semibold leading-tight tracking-[-0.02em]">Comidas a tu medida</h3><p className="mt-1.5 text-[16px] leading-[1.45] text-white/65">Calorías, macros y platos con lo que te gusta.{paid}</p></div>
          </div>
        </div>
      </div>
    </section>
  );
}

function Ring({ arcs, children }: { arcs: { color: string; from: number; share: number }[]; children: ReactNode }) {
  return (
    <span aria-hidden="true" className="relative flex h-28 w-28 shrink-0 items-center justify-center">
      <svg viewBox="0 0 40 40" className="absolute inset-0 -rotate-90" fill="none" strokeWidth="3.6" strokeLinecap="round">
        <circle cx="20" cy="20" r="17.5" stroke="rgba(255,255,255,0.1)" />
        {arcs.map(({ color, from, share }) => <circle key={color} cx="20" cy="20" r="17.5" pathLength={1} stroke={color} strokeDasharray={`${share} 1`} strokeDashoffset={-from} />)}
      </svg>
      {children}
    </span>
  );
}

/** El cierre de todas las páginas públicas: la portada de la app, a lo ancho, con las figuras en fila. */
export function CoverCta({ source }: { source: string }) {
  return (
    <section aria-labelledby="final-t" className={`${paper} overflow-hidden`}>
      <div className="mx-auto max-w-[1240px] px-6 pt-20 sm:pt-28 lg:px-10">
        <h2 id="final-t" className="max-w-[13ch] text-[clamp(44px,7vw,92px)] font-semibold leading-[0.98] tracking-[-0.05em]">Hoy toca empezar.</h2>
        <p className="mt-5 max-w-[30rem] text-[19px] leading-[1.45] text-[#13120F]/75">Unas preguntas y tienes tu rutina. Gratis y sin tarjeta.</p>
        <div className="mt-8 flex flex-wrap items-center gap-2.5">
          <AppLink to="/onboarding" onClick={cta(source)} className={`${inkButton} w-full sm:w-auto`}>Crear mi rutina gratis</AppLink>
          <AppStoreBadges source={source} />
        </div>
        <div aria-hidden="true" className="-mx-6 mt-12 flex items-end justify-center gap-1 sm:mx-0 sm:mt-6 sm:justify-between sm:gap-4">
          {["elevacion-lateral-mancuernas", "jalon-pecho", "press-inclinado-mancuernas", "peso-muerto-rumano-mancuernas"].map((slug, i) => (
            <img key={slug} src={`/figuras/poster/${slug}.webp`} alt="" loading="lazy" decoding="async" className={`h-[46vw] min-w-0 flex-1 object-contain object-bottom sm:h-[min(27vw,22rem)] ${i > 1 ? "max-sm:hidden" : ""}`} />
          ))}
        </div>
      </div>
    </section>
  );
}
