import type { ReactNode, Ref } from "react";
import { Link } from "react-router-dom";
import { Bell, ChevronRight, Dumbbell, House, Settings, TrendingUp, Check, ScanLine, Utensils, Play, Timer, Flame, Medal, Target } from "lucide-react";
import { AppLink } from "@/shared/ui/AppLink";
import { track } from "@/shared/lib/analytics";
import { hapticTap } from "@/shared/lib/native";
import ScrollReveal from "@/web/components/ScrollReveal";
import coverGym from "@/shared/assets/landing/home-gym-hero.png";
import coverBench from "@/shared/assets/academy/fases-de-la-repeticion.jpg";
import coverRack from "@/shared/assets/academy/pausas-en-las-repeticiones.jpg";
import coverRings from "@/shared/assets/academy/muscle-up.jpg";
import coverParallettes from "@/shared/assets/academy/palancas-en-calistenia.jpg";
import coverPark from "@/shared/assets/academy/como-empezar-en-calistenia.jpg";
import coverDumbbell from "@/shared/assets/academy/tempo-de-ejecucion.jpg";

/*
 * Landing con la voz de una página de producto de Apple (12-2026): poco texto, titulares enormes,
 * mucho aire y el producto de protagonista. Las pantallas del iPhone reproducen el diseño actual de la
 * app nativa (negro, tarjetas #1C1C1E de 22 pt, dorado #FFC91F) con datos de ejemplo.
 */

const GOLD = "#FFC91F";
const cta = (source: string) => () => { void hapticTap(); track("cta_click", { cta: "free_signup", source }); };
const goldPill = "inline-flex h-12 items-center justify-center rounded-full bg-primary px-8 text-[17px] font-semibold text-primary-foreground transition-[opacity,transform] hover:opacity-90 active:scale-[0.98]";

// ─── iPhone ──────────────────────────────────────────────────────────────────

function IPhone({ children, className = "", label, locked = false }: { children: ReactNode; className?: string; label: string; locked?: boolean }) {
  return (
    <div role="img" aria-label={label} className={`relative aspect-[9/19.5] rounded-[3.4rem] bg-[#1b1b1d] p-[0.55rem] shadow-[0_0_0_1px_rgba(255,255,255,0.08),0_40px_80px_-30px_rgba(0,0,0,0.9),inset_0_0_0_1px_rgba(255,255,255,0.06)] ${className}`}>
      <div className="relative flex h-full flex-col overflow-hidden rounded-[2.9rem] bg-black text-white">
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

function TabBar({ active }: { active: "hoy" | "entreno" | "progreso" }) {
  const tabs = [
    { id: "hoy", label: "Hoy", Icon: House },
    { id: "entreno", label: "Entreno", Icon: Dumbbell },
    { id: "progreso", label: "Progreso", Icon: TrendingUp },
    { id: "ajustes", label: "Ajustes", Icon: Settings },
  ] as const;
  return (
    <div aria-hidden className="absolute inset-x-3 bottom-4 flex h-[3.3rem] items-center justify-around rounded-full bg-[#1C1C1E]/95 ring-1 ring-white/[0.06]">
      {tabs.map(({ id, label, Icon }) => (
        <span key={id} className="flex flex-col items-center gap-0.5 text-[9px] font-medium" style={{ color: id === active ? GOLD : "rgba(255,255,255,0.55)" }}>
          <Icon className="h-[17px] w-[17px]" strokeWidth={1.8} />{label}
        </span>
      ))}
    </div>
  );
}

const card = "rounded-[1.35rem] bg-[#1C1C1E]";

function HoyScreen() {
  return (
    <>
      <div className="flex items-end justify-between pt-1">
        <div><p className="text-[10px] text-white/50">Autopilot</p><p className="text-[26px] font-bold leading-tight">Hoy</p></div>
        <div className="flex gap-1.5">
          <span className="flex h-8 items-center gap-1 rounded-full bg-[#1C1C1E] px-2.5 text-[13px] font-bold" style={{ color: GOLD }}><Flame className="h-3.5 w-3.5 fill-current" />8</span>
          <span className="flex h-8 w-8 items-center justify-center rounded-full bg-[#1C1C1E]"><Bell className="h-3.5 w-3.5" /></span>
        </div>
      </div>
      <div className={`relative mt-3 h-[11.5rem] overflow-hidden ${card}`}>
        <img src={coverBench} alt="" className="absolute inset-0 h-full w-full object-cover opacity-90" />
        <div className="absolute inset-0 bg-gradient-to-t from-black/90 via-black/40 to-transparent" />
        <div className="absolute inset-x-3.5 bottom-3.5">
          <p className="text-[10px] text-white/70">Sesión de hoy</p>
          <p className="text-[19px] font-bold leading-tight">Full Body A</p>
          <p className="text-[10px] text-white/70">Pecho, espalda y piernas · 6 ejercicios</p>
          <div className="mt-2.5 flex gap-2">
            <span className="flex h-8 flex-1 items-center justify-center gap-1 rounded-full text-[11px] font-semibold text-black" style={{ background: GOLD }}><Play className="h-3 w-3 fill-current" />Empezar</span>
            <span className="flex h-8 flex-1 items-center justify-center rounded-full bg-white/15 text-[11px] font-semibold">Ver sesión</span>
          </div>
        </div>
      </div>
      <div className="mt-2.5 grid grid-cols-2 gap-2.5">
        <div className={`${card} p-3`}><p className="text-[11px] font-semibold">Esta semana</p><p className="mt-0.5 text-[9.5px] text-white/50">2 de 3 sesiones</p><div className="mt-2 h-1 rounded-full bg-white/10"><div className="h-1 w-2/3 rounded-full" style={{ background: GOLD }} /></div></div>
        <div className={`${card} p-3`}><p className="text-[11px] font-semibold">Último escáner</p><p className="mt-0.5 text-[9.5px] text-white/50">Físico 7,2/10 · Ayer</p></div>
      </div>
      <div className="mt-3 flex items-center justify-between"><p className="text-[12px] font-semibold">Mejores marcas</p><p className="text-[9.5px] text-white/50">Ver todas ›</p></div>
      <div className={`mt-1.5 ${card} divide-y divide-white/[0.06]`}>
        {[["Press banca", "82,5 kg"], ["Dominadas lastradas", "+20 kg"]].map(([n, v]) => (
          <div key={n} className="flex items-center justify-between px-3 py-2.5 text-[10.5px]"><span>{n}</span><span className="font-semibold">{v}</span></div>
        ))}
      </div>
      <TabBar active="hoy" />
    </>
  );
}

function WorkoutScreen({ animated = false }: { animated?: boolean }) {
  const sets = [["1", "60 × 10", true], ["2", "62,5 × 8", true], ["3", "62,5 × 8", false]] as const;
  return (
    <>
      <div className="flex items-center justify-between pt-1">
        <span className="text-[12px] font-semibold tabular-nums">24:18</span>
        <span className="rounded-full px-3 py-1 text-[10px] font-semibold text-black" style={{ background: GOLD }}>Finalizar</span>
      </div>
      {/* La figura de la app: grafito con el músculo en dorado. Animada solo donde protagoniza (pesa 1,3 MB). */}
      <div className="mt-3 flex h-[9.5rem] items-center justify-center">
        <img src={`/figuras/${animated ? "" : "poster/"}press-banca.webp`} alt="" loading={animated ? "lazy" : "eager"} decoding="async" className="h-full w-full object-contain" />
      </div>
      <p className="mt-3 text-[17px] font-bold leading-tight">Press de banca</p>
      <p className="text-[10px] text-white/50">3 series · 8–10 reps · 2 min</p>
      <div className="mt-2.5 grid grid-cols-[1.2rem_1fr_auto] gap-y-1.5 text-[11px]">
        <span className="text-[9px] text-white/40">Serie</span><span className="text-[9px] text-white/40">kg × reps</span><span />
        {sets.map(([n, v, done]) => (
          <div key={n} className="contents">
            <span className="flex items-center text-white/60">{n}</span>
            <span className={`flex h-8 items-center rounded-[0.7rem] px-2.5 font-semibold tabular-nums ${done ? "bg-white/[0.04] text-white/60" : "bg-[#1C1C1E]"}`}>{v}</span>
            <span className="ml-2 flex h-8 w-8 items-center justify-center rounded-full" style={done ? { background: GOLD, color: "#000" } : { background: "rgba(255,255,255,0.1)" }}><Check className="h-3.5 w-3.5" strokeWidth={3} /></span>
          </div>
        ))}
      </div>
      <p className="mt-2.5 flex items-center gap-1.5 text-[10px] font-semibold" style={{ color: GOLD }}><Target className="h-3 w-3" />Reto de hoy: 62,5 kg × 9</p>
      <div className="absolute inset-x-3 bottom-4 flex h-[3.3rem] items-center gap-2.5 rounded-full bg-[#1C1C1E] px-4 ring-1 ring-white/[0.06]">
        <Timer className="h-4 w-4" style={{ color: GOLD }} />
        <div className="flex-1"><p className="text-[8.5px] text-white/50">Descanso</p><p className="text-[15px] font-bold tabular-nums leading-none">01:24</p></div>
        <span className="text-[10px] text-white/60">−15s</span><span className="text-[10px] text-white/60">+15s</span>
      </div>
    </>
  );
}

function ProgressScreen() {
  return (
    <>
      <div className="pt-1"><p className="text-[10px] text-white/50">Tu evolución</p><p className="text-[26px] font-bold leading-tight">Progreso</p></div>
      <div className="mt-2 flex rounded-full bg-[#1C1C1E] p-1 text-[10px] font-semibold">
        <span className="flex-1 rounded-full py-1.5 text-center text-black" style={{ background: GOLD }}>Resumen</span>
        <span className="flex-1 py-1.5 text-center text-white/60">Fuerza</span>
        <span className="flex-1 py-1.5 text-center text-white/60">Composición</span>
      </div>
      <div className={`mt-2.5 flex items-center gap-3 ${card} p-3`}>
        <div className="relative h-[6.5rem] w-[6.5rem] shrink-0">
          <svg viewBox="0 0 100 100" className="h-full w-full -rotate-90"><circle cx="50" cy="50" r="42" fill="none" stroke="rgba(198,161,91,0.2)" strokeWidth="8" /><circle cx="50" cy="50" r="42" fill="none" stroke={GOLD} strokeWidth="8" strokeLinecap="round" strokeDasharray="264" strokeDashoffset="72" /></svg>
          <div className="absolute inset-0 flex flex-col items-center justify-center"><p className="text-[18px] font-bold leading-none">74,2<span className="text-[9px] font-medium text-white/60"> kg</span></p><p className="mt-0.5 text-[8.5px] text-white/50">Peso actual</p></div>
        </div>
        <div className="space-y-2 text-[9.5px]">
          <div><p className="text-white/50">Hace 4 semanas</p><p className="font-semibold">76,0 kg</p></div>
          <div><p className="text-white/50">Constancia</p><p className="font-semibold">6 de 8 semanas</p></div>
        </div>
      </div>
      <p className="mt-3 text-[12px] font-semibold">Fuerza estimada</p>
      <div className={`mt-1.5 ${card} p-3`}>
        <svg viewBox="0 0 200 70" className="h-[4.6rem] w-full"><defs><linearGradient id="lg" x1="0" x2="0" y1="0" y2="1"><stop offset="0" stopColor={GOLD} stopOpacity="0.35" /><stop offset="1" stopColor={GOLD} stopOpacity="0" /></linearGradient></defs><path d="M0 60 L30 54 L60 50 L90 41 L120 37 L150 26 L180 20 L200 14 L200 70 L0 70Z" fill="url(#lg)" /><path d="M0 60 L30 54 L60 50 L90 41 L120 37 L150 26 L180 20 L200 14" fill="none" stroke={GOLD} strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round" /></svg>
        <div className="mt-1 flex items-baseline justify-between"><p className="text-[10px] text-white/50">Press banca · 1RM</p><p className="text-[13px] font-bold">98 kg <span className="text-[9px] font-semibold" style={{ color: GOLD }}>+8 %</span></p></div>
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
        <div className="min-w-0"><p className="flex justify-between text-[11px] font-semibold"><span>Te toca Empuje</span><span className="font-normal text-white/50">ahora</span></p><p className="mt-0.5 text-[10.5px] leading-[1.35] text-white/80">La última vez: 60 kg × 8 en Press de banca. ¿A por una más?</p></div>
      </div>
      <div className={`mt-3 ${card} p-4`}>
        <div className="flex items-center justify-between">
          <p><span className="block text-[52px] font-bold leading-none" style={{ color: GOLD }}>8</span><span className="text-[11px] font-semibold text-white/60">semanas seguidas</span></p>
          <Flame className="h-16 w-16 fill-current" style={{ color: GOLD }} strokeWidth={1.2} />
        </div>
        <div className="mt-4 grid grid-cols-7 gap-1">
          {["L", "M", "X", "J", "V", "S", "D"].map((d, i) => (
            <span key={d} className="flex flex-col items-center gap-1 text-[8.5px] font-semibold text-white/50">{d}
              <span className="flex h-6 w-6 items-center justify-center rounded-full" style={{ background: i === 0 || i === 2 ? "rgba(198,161,91,0.22)" : "rgba(255,255,255,0.07)", boxShadow: i === 3 ? `0 0 0 1.5px ${GOLD}` : undefined }}>{(i === 0 || i === 2) && <Flame className="h-3 w-3 fill-current" style={{ color: GOLD }} />}</span>
            </span>
          ))}
        </div>
      </div>
      <div className={`mt-3 flex items-center gap-2.5 ${card} p-3`}>
        <Medal className="h-5 w-5" style={{ color: GOLD }} /><div><p className="text-[9.5px] text-white/50">Logro desbloqueado</p><p className="text-[12px] font-semibold">Diez toneladas</p></div>
      </div>
    </>
  );
}

// ─── Secciones ───────────────────────────────────────────────────────────────

export function AppleHero({ ctaRef }: { ctaRef: Ref<HTMLDivElement> }) {
  return (
    <section aria-labelledby="hero-t" className="relative isolate overflow-hidden bg-black pt-20 sm:pt-28">
      <div aria-hidden className="pointer-events-none absolute left-1/2 top-[22rem] -z-10 h-[46rem] w-[70rem] -translate-x-1/2 rounded-full bg-[radial-gradient(closest-side,rgba(198,161,91,0.28),transparent)] blur-2xl" />
      <div className="mx-auto max-w-[980px] px-6 text-center">
        <p className="text-[17px] font-semibold" style={{ color: GOLD }}>Autopilot</p>
        <h1 id="hero-t" className="mt-2 text-[clamp(48px,8vw,96px)] font-semibold leading-[1.02] tracking-[-0.045em] text-white">
          Entrena con plan.<br /><span className="text-white/55">Progresa sin pensar.</span>
        </h1>
        <p className="mx-auto mt-6 max-w-[560px] text-[19px] leading-[1.45] text-white/65 sm:text-[21px]">
          Gimnasio y calistenia en una sola rutina. Cada serie, guardada. La próxima carga, calculada.
        </p>
        <div ref={ctaRef} className="mt-9 flex flex-wrap items-center justify-center gap-x-8 gap-y-4">
          <AppLink to="/signup" onClick={cta("hero")} className={goldPill}>Empezar gratis</AppLink>
          <Link to="#producto" className="inline-flex min-h-11 items-center gap-0.5 text-[17px] font-medium" style={{ color: GOLD }}>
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
        <div aria-hidden className="pointer-events-none absolute inset-x-0 bottom-0 h-40 bg-gradient-to-t from-black to-transparent" />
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
          <p className="text-[17px] font-semibold" style={{ color: GOLD }}>{kicker}</p>
          <h2 className="mt-2 text-[clamp(40px,5.5vw,64px)] font-semibold leading-[1.04] tracking-[-0.04em] text-white">{title}</h2>
          <p className="mx-auto mt-5 max-w-[460px] text-[19px] leading-[1.5] text-white/60 lg:mx-0">{text}</p>
          <ul className="mx-auto mt-8 max-w-[460px] space-y-3 text-left lg:mx-0">
            {points.map((p) => (
              <li key={p} className="flex items-start gap-3 text-[16px] text-white/80">
                <span className="mt-0.5 flex h-5 w-5 shrink-0 items-center justify-center rounded-full" style={{ background: "rgba(198,161,91,0.16)", color: GOLD }}><Check className="h-3 w-3" strokeWidth={3} /></span>{p}
              </li>
            ))}
          </ul>
        </div>
        <div className="relative flex justify-center">
          <div aria-hidden className="absolute inset-0 -z-10 m-auto h-[80%] w-[80%] rounded-full bg-[radial-gradient(closest-side,rgba(198,161,91,0.18),transparent)] blur-2xl" />
          {children}
        </div>
      </div>
    </ScrollReveal>
  );
}

export function AppleFeatures() {
  return (
    <section id="producto" aria-label="Cómo funciona Autopilot" className="scroll-mt-16 bg-black">
      <Feature kicker="Entreno" title={<>Cada serie,<br />recordada.</>}
        text="Marca la serie y empieza el descanso. Antes de cada una ves lo que levantaste la última vez."
        points={["Peso y repeticiones de la vez anterior", "Descanso automático con aviso", "En la pantalla de bloqueo y en la Isla Dinámica"]}>
        <IPhone label="Pantalla de entreno de ejemplo" className="w-[min(80vw,18rem)]"><WorkoutScreen animated /></IPhone>
      </Feature>
      <Feature flip kicker="Progreso" title={<>Tu evolución,<br />a la vista.</>}
        text="Peso, fuerza y constancia en un vistazo. Sin hojas de cálculo."
        points={["Anillo de constancia semanal", "Fuerza estimada por ejercicio", "Récords personales automáticos"]}>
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
    <section aria-labelledby="hl-t" className="bg-black px-6 py-24 sm:py-32">
      <ScrollReveal>
        <h2 id="hl-t" className="mx-auto max-w-[900px] text-center text-[clamp(40px,5.5vw,64px)] font-semibold leading-[1.04] tracking-[-0.04em] text-white">
          El plan piensa.<br /><span className="text-white/55">Tú entrenas.</span>
        </h2>
        <div className="mx-auto mt-16 grid max-w-[1100px] gap-4 md:grid-cols-3">
          {items.map(({ Icon, title, text }) => (
            <div key={title} className="rounded-[2rem] bg-[#141416] p-8 ring-1 ring-white/[0.06]">
              <span className="flex h-12 w-12 items-center justify-center rounded-full" style={{ background: "rgba(198,161,91,0.14)", color: GOLD }}><Icon className="h-6 w-6" strokeWidth={1.8} /></span>
              <p className="mt-6 text-[24px] font-semibold tracking-[-0.02em] text-white">{title}</p>
              <p className="mt-2 text-[17px] leading-[1.5] text-white/60">{text}</p>
            </div>
          ))}
        </div>
      </ScrollReveal>
    </section>
  );
}

/** Las figuras de la app: el mismo estilo en la web y en el entreno, con el músculo que trabaja en dorado. */
export function AppleFigures() {
  const figures = [
    ["press-banca", "Press de banca", "Pecho"], ["hip-thrust", "Hip thrust", "Glúteo"], ["jalon-pecho", "Jalón al pecho", "Espalda"],
    ["peso-muerto-rumano-mancuernas", "Peso muerto rumano", "Femoral"], ["elevacion-lateral-mancuernas", "Elevación lateral", "Hombro"], ["prensa", "Prensa", "Pierna"],
  ];
  return (
    <section aria-labelledby="fig-t" className="bg-black px-6 py-24 sm:py-32">
      <ScrollReveal>
        <div className="mx-auto max-w-[1100px]">
          <h2 id="fig-t" className="text-center text-[clamp(40px,5.5vw,64px)] font-semibold leading-[1.04] tracking-[-0.04em] text-white">Mira. Y hazlo.</h2>
          <p className="mx-auto mt-5 max-w-[560px] text-center text-[19px] leading-[1.5] text-white/60">Cada ejercicio se mueve en la app. En dorado, el músculo que trabaja.</p>
          <ul className="mt-14 grid grid-cols-2 gap-3 md:grid-cols-3">
            {figures.map(([slug, name, muscle]) => (
              <li key={slug} className="rounded-[1.75rem] bg-[#141416] p-5 ring-1 ring-white/[0.06]">
                <img src={`/figuras/poster/${slug}.webp`} alt="" loading="lazy" decoding="async" className="mx-auto h-32 w-full object-contain sm:h-48" />
                <p className="mt-4 text-[17px] font-semibold leading-tight text-white sm:text-[19px]">{name}</p>
                <p className="mt-0.5 text-[15px]" style={{ color: GOLD }}>{muscle}</p>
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
    <section aria-labelledby="any-t" className="bg-black px-6 py-24 sm:py-32">
      <ScrollReveal>
        <div className="mx-auto max-w-[1100px]">
          <h2 id="any-t" className="text-center text-[clamp(40px,5.5vw,64px)] font-semibold leading-[1.04] tracking-[-0.04em] text-white">Donde entrenes.</h2>
          <p className="mx-auto mt-5 max-w-[560px] text-center text-[19px] leading-[1.5] text-white/60">Pesas, barra y anillas en el mismo plan. Dices con qué entrenas y la rutina se adapta.</p>
          <div className="mt-14 grid auto-rows-[11rem] grid-cols-2 gap-3 sm:auto-rows-[14rem] md:grid-cols-4">
            {tiles.map(({ src, label, big }) => (
              <figure key={label} className={`group relative overflow-hidden rounded-[1.75rem] bg-[#141416] ${big ? "col-span-2 row-span-2" : ""}`}>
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
