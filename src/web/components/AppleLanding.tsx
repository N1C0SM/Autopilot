import type { ReactNode, Ref } from "react";
import { Link } from "react-router-dom";
import { CircleHelp, ChevronDown, ChevronRight, Check, Flame, Info, MoreHorizontal, Plus, ScanLine, TrendingUp, Utensils } from "lucide-react";
import { ProgressIcon, ProgressIconFill, StrengthIcon, TodayIcon, TodayIconFill } from "@/app/components/mobile/tabIcons";
import { MuscleMapFigure } from "@/app/components/dashboard/MuscleMapFigure";
import { MedalArt, PlateArt } from "@/app/components/habit/ProgressArt";
import { ACHIEVEMENTS } from "@/shared/lib/habit";
import { RANK_COLORS } from "@/shared/lib/muscleRanks";
import { AppLink } from "@/shared/ui/AppLink";
import { track } from "@/shared/lib/analytics";
import { hapticTap } from "@/shared/lib/native";
import ScrollReveal from "@/web/components/ScrollReveal";
import coverGym from "@/shared/assets/landing/home-gym-hero.png";
import coverRack from "@/shared/assets/academy/pausas-en-las-repeticiones.jpg";
import coverRings from "@/shared/assets/academy/muscle-up.jpg";
import coverParallettes from "@/shared/assets/academy/palancas-en-calistenia.jpg";
import coverPark from "@/shared/assets/academy/como-empezar-en-calistenia.jpg";
import coverDumbbell from "@/shared/assets/academy/tempo-de-ejecucion.jpg";

/*
 * Landing con la voz de una página de producto de Apple (12-2026): poco texto, titulares enormes,
 * mucho aire y el producto de protagonista. Las pantallas del iPhone reproducen el diseño actual de la
 * app nativa (negro, tarjetas carbón, blanco roto y oliva) con datos de ejemplo.
 */

/** Los colores de la app en oscuro: oliva para el progreso, naranja solo para la racha y blanco roto detrás de cada figura. */
const OLIVE = "#A7B573";
const STREAK = "#FF943D";
const figureTile = "bg-[#EEE6D8]";
const cta = (source: string) => () => { void hapticTap(); track("cta_click", { cta: "free_signup", source }); };
const mainPill = "inline-flex h-12 items-center justify-center rounded-[14px] bg-[#F6F2E9] px-8 text-[17px] font-semibold text-[#13120F] transition-[opacity,transform] hover:opacity-90 active:scale-[0.98]";

// ─── iPhone ──────────────────────────────────────────────────────────────────

function IPhone({ children, className = "", label, locked = false }: { children: ReactNode; className?: string; label: string; locked?: boolean }) {
  return (
    <div role="img" aria-label={label} className={`on-dark relative aspect-[9/19.5] rounded-[3.4rem] bg-[#1d1c19] p-[0.55rem] shadow-[0_0_0_1px_rgba(255,255,255,0.08),0_40px_80px_-30px_rgba(0,0,0,0.9),inset_0_0_0_1px_rgba(255,255,255,0.06)] ${className}`}>
      <div className="relative flex h-full flex-col overflow-hidden rounded-[2.9rem] bg-[#13120F] text-white">
        <div aria-hidden className="absolute left-1/2 top-[0.7rem] z-20 h-[1.6rem] w-[5.6rem] -translate-x-1/2 rounded-full bg-black" />
        <div aria-hidden className="flex shrink-0 items-center justify-between px-7 pb-1 pt-[0.95rem] text-[12px] font-semibold">
          {/* Bloqueado, la hora ya va en grande. */}
          <span>{locked ? "" : "9:41"}</span>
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
          <p className="pb-0.5"><span className="block text-[22px] font-bold leading-tight">Push</span><span className="mt-0.5 block text-[10.5px] leading-[1.3] text-[#13120F]/75">Pecho y tríceps · 40 min</span></p>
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

function WorkoutScreen({ animated = false }: { animated?: boolean }) {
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
      {/* La figura de la app: grafito con el músculo en oliva, sobre blanco roto. Animada solo donde protagoniza (pesa 1,3 MB). */}
      <div className={`relative mt-2.5 flex h-[7rem] items-center justify-center rounded-[0.95rem] ${figureTile} p-1.5`}>
        <img src={`/figuras/${animated ? "" : "poster/"}press-banca.webp`} alt="" loading={animated ? "lazy" : "eager"} decoding="async" className="h-full w-full object-contain" />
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
        <div className={`${card} p-3`}><p className="text-[9.5px] text-white/55">Logros</p><MedalArt item={medal} progress={1} className="mx-auto my-2 h-[4.4rem] w-[4.4rem]" /><p className="text-[11px] font-semibold">6 <span className="font-normal text-white/55">de {ACHIEVEMENTS.length}</span></p><p className="truncate text-[9px] text-white/55">Siguiente: constante</p></div>
      </div>
      <TabBar active="progreso" />
    </>
  );
}

/** Pantalla de bloqueo con el aviso a tu hora y, debajo, la racha: el ciclo entero de un vistazo. */
function StreakScreen() {
  return (
    <>
      <div className="pt-3 text-center"><p className="text-[11px] font-medium text-white/60">Jueves, 18 de junio</p><p className="text-[54px] font-semibold leading-none tracking-[-0.03em]">17:30</p></div>
      <div className="mt-5 flex gap-2.5 rounded-[1.35rem] bg-white/[0.13] p-3">
        <img src="/pwa-192.png" alt="" className="h-9 w-9 shrink-0 rounded-[0.6rem]" />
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
              <span className="flex h-6 w-6 items-center justify-center rounded-full" style={{ background: i === 0 || i === 2 ? "rgba(255,255,255,0.09)" : "rgba(255,255,255,0.07)", boxShadow: i === 3 ? `0 0 0 1.5px ${OLIVE}` : undefined }}>{(i === 0 || i === 2) && <Flame className="h-3 w-3 fill-current" style={{ color: STREAK }} />}</span>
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

export function AppleHero({ ctaRef }: { ctaRef: Ref<HTMLDivElement> }) {
  return (
    <section aria-labelledby="hero-t" className="relative isolate overflow-hidden bg-[#13120F] pt-20 sm:pt-28">
      <div aria-hidden className="pointer-events-none absolute left-1/2 top-[22rem] -z-10 h-[46rem] w-[70rem] -translate-x-1/2 rounded-full bg-[radial-gradient(closest-side,rgba(255,255,255,0.09),transparent)] blur-2xl" />
      <div className="mx-auto max-w-[980px] px-6 text-center">
        <p className="text-[17px] font-semibold" style={{ color: OLIVE }}>Autopilot</p>
        <h1 id="hero-t" className="mt-2 text-[clamp(48px,8vw,96px)] font-semibold leading-[1.02] tracking-[-0.045em] text-white">
          Entrena con plan.<br /><span className="text-white/55">Progresa sin pensar.</span>
        </h1>
        <p className="mx-auto mt-6 max-w-[560px] text-[19px] leading-[1.45] text-white/65 sm:text-[21px]">
          Gimnasio y calistenia en una sola rutina. Cada serie, guardada. La próxima carga, calculada.
        </p>
        <div ref={ctaRef} className="mt-9 flex flex-wrap items-center justify-center gap-x-8 gap-y-4">
          <AppLink to="/signup" onClick={cta("hero")} className={mainPill}>Empezar gratis</AppLink>
          <Link to="#producto" className="inline-flex min-h-11 items-center gap-0.5 text-[17px] font-medium" style={{ color: OLIVE }}>
            Ver cómo funciona <ChevronRight className="h-4 w-4" />
          </Link>
        </div>
        <p className="mt-4 text-[14px] text-white/45">Gratis para empezar · Sin tarjeta</p>
      </div>
      {/* El producto: tres iPhone, el del centro delante, como una keynote. */}
      <div className="relative mx-auto mt-16 flex max-w-[1100px] items-end justify-center px-4 pb-10 sm:mt-20">
        <IPhone label="Pantalla de entreno de ejemplo" className="hidden w-[15rem] translate-x-10 translate-y-10 rotate-[-4deg] opacity-80 md:block"><WorkoutScreen /></IPhone>
        <IPhone label="Pantalla Hoy de ejemplo" className="relative z-10 w-[min(82vw,18.5rem)] landing-hero-phone"><HoyScreen /></IPhone>
        <IPhone label="Pantalla de progreso de ejemplo" className="hidden w-[15rem] -translate-x-10 translate-y-10 rotate-[4deg] opacity-80 md:block"><ProgressScreen /></IPhone>
        <div aria-hidden className="pointer-events-none absolute inset-x-0 bottom-0 h-40 bg-gradient-to-t from-[#13120F] to-transparent" />
      </div>
    </section>
  );
}

/** Bloque de producto: texto grande a un lado y el iPhone al otro (se alterna). */
function Feature({ kicker, title, text, points, flip, children }: { kicker: string; title: ReactNode; text: string; points: string[]; flip?: boolean; children: ReactNode }) {
  return (
    <ScrollReveal>
      <div className={`mx-auto grid max-w-[1100px] items-center gap-12 px-6 py-24 sm:py-32 lg:grid-cols-2 lg:gap-20 ${flip ? "lg:[&>*:first-child]:order-2" : ""}`}>
        <div className="text-center lg:text-left">
          <p className="text-[17px] font-semibold" style={{ color: OLIVE }}>{kicker}</p>
          <h2 className="mt-2 text-[clamp(40px,5.5vw,64px)] font-semibold leading-[1.04] tracking-[-0.04em] text-white">{title}</h2>
          <p className="mx-auto mt-5 max-w-[460px] text-[19px] leading-[1.5] text-white/60 lg:mx-0">{text}</p>
          <ul className="mx-auto mt-8 max-w-[460px] space-y-3 text-left lg:mx-0">
            {points.map((p) => (
              <li key={p} className="flex items-start gap-3 text-[16px] text-white/80">
                <span className="mt-0.5 flex h-5 w-5 shrink-0 items-center justify-center rounded-full" style={{ background: "rgba(255,255,255,0.09)", color: OLIVE }}><Check className="h-3 w-3" strokeWidth={3} /></span>{p}
              </li>
            ))}
          </ul>
        </div>
        <div className="relative flex justify-center">
          <div aria-hidden className="absolute inset-0 -z-10 m-auto h-[80%] w-[80%] rounded-full bg-[radial-gradient(closest-side,rgba(255,255,255,0.07),transparent)] blur-2xl" />
          {children}
        </div>
      </div>
    </ScrollReveal>
  );
}

export function AppleFeatures() {
  return (
    <section id="producto" aria-label="Cómo funciona Autopilot" className="scroll-mt-16 bg-[#13120F]">
      <Feature kicker="Entreno" title={<>Cada serie,<br />recordada.</>}
        text="Marca la serie y empieza el descanso. Antes de cada una ves lo que levantaste la última vez."
        points={["Peso y repeticiones de la vez anterior", "Descanso automático con aviso", "En la pantalla de bloqueo y en la Isla Dinámica"]}>
        <IPhone label="Pantalla de entreno de ejemplo" className="w-[min(80vw,18rem)]"><WorkoutScreen animated /></IPhone>
      </Feature>
      <Feature flip kicker="Progreso" title={<>Tu evolución,<br />a la vista.</>}
        text="Qué músculo va fuerte, cuál se queda atrás y cuánto has subido. Sin hojas de cálculo."
        points={["Cada músculo, con su nivel", "Tu mejor marca de cada ejercicio y cómo ha subido", "Logros y racha que se cuentan solos"]}>
        <IPhone label="Pantalla de progreso de ejemplo" className="w-[min(80vw,18rem)]"><ProgressScreen /></IPhone>
      </Feature>
      <Feature kicker="Constancia" title={<>Vuelves<br />porque engancha.</>}
        text="Un reto en cada sesión, una racha que apetece cuidar y un aviso justo a tu hora."
        points={["Racha semanal con un comodín al mes", "Avisos en el iPhone los días que sueles entrenar", "Niveles de fuerza, logros y racha con amigos"]}>
        <IPhone locked label="Aviso de entreno y racha de ejemplo" className="w-[min(80vw,18rem)]"><StreakScreen /></IPhone>
      </Feature>
    </section>
  );
}

/** Tres cosas que hace el plan por ti, en tarjetas grandes y tranquilas. */
export function AppleHighlights() {
  const items = [
    { Icon: TrendingUp, title: "Sube cuando toca", text: "Autopilot compara cada sesión con la anterior y te propone la próxima carga." },
    { Icon: ScanLine, title: "Escáner corporal", text: "Dos fotos y la IA te da tu nota de físico y qué mejorar primero." },
    { Icon: Utensils, title: "Nutrición a tu medida", text: "Calorías y macros calculados con tu peso y tu objetivo." },
  ];
  return (
    <section aria-labelledby="hl-t" className="bg-[#13120F] px-6 py-24 sm:py-32">
      <ScrollReveal>
        <h2 id="hl-t" className="mx-auto max-w-[900px] text-center text-[clamp(40px,5.5vw,64px)] font-semibold leading-[1.04] tracking-[-0.04em] text-white">
          El plan piensa.<br /><span className="text-white/55">Tú entrenas.</span>
        </h2>
        <div className="mx-auto mt-16 grid max-w-[1100px] gap-4 md:grid-cols-3">
          {items.map(({ Icon, title, text }) => (
            <div key={title} className="rounded-[2rem] bg-[#171612] p-8 ring-1 ring-white/[0.06]">
              <span className="flex h-12 w-12 items-center justify-center rounded-full" style={{ background: "rgba(255,255,255,0.09)", color: OLIVE }}><Icon className="h-6 w-6" strokeWidth={1.8} /></span>
              <p className="mt-6 text-[24px] font-semibold tracking-[-0.02em] text-white">{title}</p>
              <p className="mt-2 text-[17px] leading-[1.5] text-white/60">{text}</p>
            </div>
          ))}
        </div>
      </ScrollReveal>
    </section>
  );
}

/** Las figuras de la app: el mismo estilo en la web y en el entreno, con el músculo que trabaja en oliva. */
export function AppleFigures() {
  const figures = [
    ["press-banca", "Press de banca", "Pecho"], ["hip-thrust", "Hip thrust", "Glúteo"], ["jalon-pecho", "Jalón al pecho", "Espalda"],
    ["peso-muerto-rumano-mancuernas", "Peso muerto rumano", "Femoral"], ["elevacion-lateral-mancuernas", "Elevación lateral", "Hombro"], ["prensa", "Prensa", "Pierna"],
  ];
  return (
    <section aria-labelledby="fig-t" className="bg-[#13120F] px-6 py-24 sm:py-32">
      <ScrollReveal>
        <div className="mx-auto max-w-[1100px]">
          <h2 id="fig-t" className="text-center text-[clamp(40px,5.5vw,64px)] font-semibold leading-[1.04] tracking-[-0.04em] text-white">Mira. Y hazlo.</h2>
          <p className="mx-auto mt-5 max-w-[560px] text-center text-[19px] leading-[1.5] text-white/60">Cada ejercicio se mueve en la app. En oliva, el músculo que trabaja.</p>
          <ul className="mt-14 grid grid-cols-2 gap-3 md:grid-cols-3">
            {figures.map(([slug, name, muscle]) => (
              <li key={slug} className="rounded-[1.75rem] bg-[#171612] p-3 pb-5 ring-1 ring-white/[0.06]">
                <img src={`/figuras/poster/${slug}.webp`} alt="" loading="lazy" decoding="async" className={`h-36 w-full rounded-[1.1rem] object-contain p-3 sm:h-52 ${figureTile}`} />
                <p className="mt-4 px-2 text-[17px] font-semibold leading-tight text-white sm:text-[19px]">{name}</p>
                <p className="mt-0.5 px-2 text-[15px]" style={{ color: OLIVE }}>{muscle}</p>
              </li>
            ))}
          </ul>
        </div>
      </ScrollReveal>
    </section>
  );
}

/** Donde entrenes: fotos a sangre en mosaico, como la galería de una página de producto. */
export function AppleAnywhere() {
  const tiles = [
    { src: coverRack, label: "Gimnasio", big: true },
    { src: coverRings, label: "Anillas" },
    { src: coverDumbbell, label: "Mancuernas" },
    { src: coverParallettes, label: "En casa" },
    { src: coverPark, label: "Al aire libre" },
  ];
  return (
    <section aria-labelledby="any-t" className="bg-[#13120F] px-6 py-24 sm:py-32">
      <ScrollReveal>
        <div className="mx-auto max-w-[1100px]">
          <h2 id="any-t" className="text-center text-[clamp(40px,5.5vw,64px)] font-semibold leading-[1.04] tracking-[-0.04em] text-white">Donde entrenes.</h2>
          <p className="mx-auto mt-5 max-w-[560px] text-center text-[19px] leading-[1.5] text-white/60">Pesas, barra y anillas en el mismo plan. Dices con qué entrenas y la rutina se adapta.</p>
          <div className="mt-14 grid auto-rows-[11rem] grid-cols-2 gap-3 sm:auto-rows-[14rem] md:grid-cols-4">
            {tiles.map(({ src, label, big }) => (
              <figure key={label} className={`group relative overflow-hidden rounded-[1.75rem] bg-[#171612] ${big ? "col-span-2 row-span-2" : ""}`}>
                <img src={src} alt="" loading="lazy" className="absolute inset-0 h-full w-full object-cover transition-transform duration-700 group-hover:scale-[1.04]" />
                <div className="absolute inset-0 bg-gradient-to-t from-black/75 via-transparent to-transparent" />
                <figcaption className="absolute bottom-4 left-5 text-[19px] font-semibold text-white">{label}</figcaption>
              </figure>
            ))}
          </div>
        </div>
      </ScrollReveal>
    </section>
  );
}

export { coverGym };
