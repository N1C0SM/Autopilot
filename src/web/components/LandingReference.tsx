import type { ReactNode, Ref } from "react";
import { Link } from "react-router-dom";
import { ArrowRight, Check, Dumbbell, House, Apple as NutritionIcon, TrendingUp } from "lucide-react";
import { AppLink } from "@/shared/ui/AppLink";
import { BrandMark } from "@/shared/components/ui/brand-mark";
import AppStoreBadges from "@/web/components/AppStoreBadges";
import { track } from "@/shared/lib/analytics";
import { hapticTap } from "@/shared/lib/native";
import { usePlanAvailability } from "@/shared/lib/planCatalog";
import type { PlanKey } from "@/shared/config/tiers";
import { pillGold, pillLine } from "@/web/components/LandingSections";
import { PhoneAppBar, PhoneFrame, PhoneHome, PhoneTabBar } from "@/web/components/PublicPhone";
import { PublicTrainingScreen } from "@/web/components/PublicAppScreen";
import heroAthlete from "@/shared/assets/landing/hero-athlete.jpg";

const cta = (source: string) => () => { void hapticTap(); track("cta_click", { cta: "free_signup", source }); };
const price = (n: number) => Number.isInteger(n) ? String(n) : n.toFixed(2).replace(".", ",");

const TABS = [
  { key: "home",      label: "Hoy",        icon: House },
  { key: "library",   label: "Ejercicios", icon: Dumbbell },
  { key: "nutrition", label: "Nutrición",  icon: NutritionIcon },
  { key: "progress",  label: "Progreso",   icon: TrendingUp },
] as const;

// ─── HERO ─────────────────────────────────────────────────────────────────────
// El producto, visible. No copy. No explicación. El tracker corriendo.

export function RefHero({ ctaRef }: { ctaRef: Ref<HTMLDivElement> }) {
  const plans = usePlanAvailability();

  return (
    <section aria-labelledby="hero-t" className="relative isolate overflow-hidden bg-background">

      {/* Foto real del atleta — fondo derecho, desvanecido hacia el centro */}
      <img
        src={heroAthlete} alt="" aria-hidden="true" width={1600} height={1008}
        {...({ fetchpriority: "high" } as Record<string, string>)}
        className="absolute inset-0 -z-10 h-full w-full object-cover object-[70%_15%] opacity-25 lg:opacity-0"
      />
      <img
        src={heroAthlete} alt="" aria-hidden="true" width={1600} height={1008}
        className="absolute inset-y-0 right-0 -z-10 hidden h-full w-[55%] object-cover object-[75%_20%] opacity-60 lg:block"
      />
      {/* Fade izquierda sobre la foto */}
      <div aria-hidden="true" className="absolute inset-y-0 left-0 -z-10 hidden w-[55%] bg-gradient-to-r from-background via-background to-transparent lg:block" />
      <div aria-hidden="true" className="absolute inset-x-0 bottom-0 -z-10 h-48 bg-gradient-to-t from-background to-transparent" />

      <div className="mx-auto grid min-h-[100svh] max-w-[1400px] items-center px-6 pb-24 pt-20 sm:px-10 lg:grid-cols-[1fr_500px] lg:gap-0 lg:px-16">

        {/* Izquierda — el título como afirmación técnica, no slogan */}
        <div className="max-w-[600px]">
          <p className="text-[11px] font-bold uppercase tracking-[0.22em] text-primary/70">
            Fuerza libre · Calistenia · Nutrición
          </p>

          <h1 id="hero-t" className="mt-6 text-[clamp(48px,7.5vw,88px)] font-bold leading-[0.95] tracking-[-0.045em]">
            El registro
            <br />
            que no pierde
            <br />
            <span className="text-primary">el tiempo.</span>
          </h1>

          <p className="mt-7 max-w-[460px] text-[18px] leading-[28px] text-foreground/60 sm:text-[19px]">
            Anota peso y reps mientras entrenas. El cronómetro arranca solo.
            El peso de la última sesión aparece antes de que lo busques.
          </p>

          <div ref={ctaRef} className="mt-10 flex flex-wrap items-center gap-3">
            <AppLink to="/onboarding" onClick={cta("hero")} className={`${pillGold} h-14 px-10 text-[16px]`}>
              Empezar gratis <ArrowRight className="h-4 w-4" />
            </AppLink>
            <AppStoreBadges size="compact" />
          </div>
          <p className="mt-4 text-[13px] text-foreground/35">Sin tarjeta · Gratis para siempre</p>
        </div>

        {/* Derecha — el tracker real en acción, sin marco de teléfono */}
        <div aria-hidden="true" className="pointer-events-none hidden select-none lg:flex lg:items-center lg:justify-center">
          <div className="relative">
            {/* Glow dorado tenue detrás del producto */}
            <div className="absolute -inset-12 rounded-[60px] bg-[radial-gradient(ellipse_at_50%_60%,hsl(var(--primary)/0.10),transparent_70%)] blur-3xl" />
            {/* El tracker — pantalla real, sin carcasa, en una surface card */}
            <div className="relative w-[320px] rounded-[28px] bg-card/80 p-5 shadow-[0_40px_80px_-20px_rgba(0,0,0,0.8)] ring-1 ring-white/[0.06] backdrop-blur-sm">
              <PublicTrainingScreen active done={1} />
            </div>
          </div>
        </div>

        {/* Mobile — teléfono compacto */}
        <div aria-hidden="true" className="pointer-events-none mx-auto mt-12 w-full max-w-[260px] select-none lg:hidden">
          <PhoneFrame screenClassName="h-[36rem]">
            <PhoneAppBar avatar="A" />
            <div className="min-h-0 flex-1 overflow-hidden px-4 pb-24 pt-3">
              <PhoneHome plans={plans} name="Alex" heading />
            </div>
            <PhoneTabBar tabs={TABS} active="home" onSelect={() => undefined} disabled />
          </PhoneFrame>
        </div>
      </div>
    </section>
  );
}

// ─── PLANES ───────────────────────────────────────────────────────────────────
// Dos superficies de titanio. Precio grande. Sin jerarquía de marketing.

export function RefPlans({ onSelect, innerRef }: { onSelect: (plan: PlanKey) => void; innerRef: Ref<HTMLElement> }) {
  const a = usePlanAvailability();
  const free = a.plans.find((p) => p.key === "free");
  const plus = a.plus ? a.plans.find((p) => p.key === "training") : undefined;

  return (
    <section id="precios" ref={innerRef} aria-labelledby="precios-t" className="scroll-mt-20 px-6 py-24 sm:px-10 sm:py-32">
      <div className="mx-auto max-w-6xl">

        {/* Cabecera — asimétrica, sin centrar */}
        <div className="mb-16 flex flex-col gap-4 sm:flex-row sm:items-end sm:justify-between">
          <h2 id="precios-t" className="text-[clamp(38px,5.5vw,64px)] font-bold leading-[1.0] tracking-[-0.04em]">
            Empieza gratis.
            <br />
            <span className="text-foreground/35">Decide después.</span>
          </h2>
          <p className="max-w-[280px] text-[15px] leading-[24px] text-foreground/40 sm:text-right">
            Sin fecha límite. Cuando veas el progreso, ya sabrás.
          </p>
        </div>

        {/* Las dos cards pegadas (gap-px) — como dos piezas de titanio */}
        <div className="overflow-hidden rounded-[28px] border border-border/50 sm:flex lg:max-w-2xl">

          {free && (
            <div className="flex flex-1 flex-col p-8 sm:border-r sm:border-border/50">
              <p className="text-[11px] font-bold uppercase tracking-[0.18em] text-foreground/35">{free.name}</p>
              <div className="mt-4 flex items-baseline gap-2">
                <span className="font-figure text-[64px] font-bold leading-none tracking-[-0.03em] tabular-nums">0</span>
                <span className="text-[20px] font-semibold text-foreground/40">€</span>
              </div>
              <p className="mt-1 text-[13px] text-foreground/35">Para siempre</p>
              <ul className="mt-8 flex-1 space-y-3 border-t border-border/40 pt-6">
                {free.features.slice(0, 5).map((f) => (
                  <li key={f} className="flex gap-3 text-[14px] text-foreground/65">
                    <Check className="mt-0.5 h-4 w-4 shrink-0 text-primary" />{f}
                  </li>
                ))}
              </ul>
              <button type="button" onClick={() => onSelect("free")} className={`${pillLine} mt-8 h-12 w-full text-[15px]`}>
                Crear cuenta
              </button>
            </div>
          )}

          {plus && (
            <div className="relative flex flex-1 flex-col p-8">
              {/* Línea dorada de 2px arriba — el único ornamento */}
              <div aria-hidden="true" className="absolute inset-x-0 top-0 h-[2px] bg-primary" />
              <p className="text-[11px] font-bold uppercase tracking-[0.18em] text-primary">{plus.name}</p>
              <div className="mt-4 flex items-baseline gap-2">
                <span className="font-figure text-[64px] font-bold leading-none tracking-[-0.03em] tabular-nums">{price(plus.price)}</span>
                <span className="text-[20px] font-semibold text-foreground/40">€</span>
              </div>
              <p className="mt-1 text-[13px] text-foreground/35">al mes · 7 días gratis</p>
              <ul className="mt-8 flex-1 space-y-3 border-t border-border/40 pt-6">
                {plus.features.slice(0, 5).map((f) => (
                  <li key={f} className="flex gap-3 text-[14px] text-foreground/65">
                    <Check className="mt-0.5 h-4 w-4 shrink-0 text-primary" />{f}
                  </li>
                ))}
              </ul>
              <button type="button" onClick={() => onSelect("training")} className={`${pillGold} mt-8 h-12 w-full text-[15px]`}>
                Probar {plus.name} <ArrowRight className="h-4 w-4" />
              </button>
            </div>
          )}
        </div>

        <p className="mt-6 text-[13px] text-foreground/35">
          <Link to="/planes" className="underline-offset-4 hover:text-foreground/60 hover:underline">
            Comparativa completa →
          </Link>
        </p>
      </div>
    </section>
  );
}

// ─── FUNDADOR ─────────────────────────────────────────────────────────────────
// No hay foto. No hay ficha. La cita a 56px es el diseño.

export function RefFounder() {
  return (
    <section id="historia" aria-labelledby="historia-t" className="scroll-mt-20 border-t border-border/40">
      <div className="mx-auto max-w-6xl px-6 py-24 sm:px-10 sm:py-32">

        {/* La cita primero y grande — no hay ornamento, el texto es el diseño */}
        <blockquote id="historia-t">
          <p className="max-w-5xl text-[clamp(28px,4.2vw,56px)] font-bold leading-[1.12] tracking-[-0.03em]">
            "Empecé con una barra de dominadas en casa.{" "}
            <span className="text-foreground/35">A los 14 llegué al gimnasio.</span>{" "}
            Las apps me obligaban a elegir.{" "}
            <span className="text-foreground/35">Así que me lo programé yo.</span>"
          </p>
        </blockquote>

        {/* Firma + cuerpo — tres columnas asimétricas */}
        <div className="mt-14 grid gap-10 border-t border-border/40 pt-10 sm:grid-cols-[180px_1fr_1fr] sm:items-start sm:gap-12">
          <div>
            <p className="text-[14px] font-semibold">Nicolás San Marcos</p>
            <p className="mt-1 text-[13px] text-foreground/35">Fundador · Autopilot</p>
          </div>
          <p className="text-[16px] leading-[27px] text-foreground/50">
            Autopilot nace de años entrenando calistenia y peso libre sin encontrar
            una app que los entendiera juntos. Quería un sistema que lo gestionara
            todo, adaptado a cómo entreno yo — no uno que me obligara a elegir estilo.
          </p>
          <p className="text-[16px] leading-[27px] text-foreground/50">
            Aprendí a programar para construirla. Hoy es la herramienta
            que yo mismo uso cada día. Un producto, una persona detrás.
            Sin inversores, sin equipo de marketing, sin atajos.
          </p>
        </div>
      </div>
    </section>
  );
}

// ─── FINAL CTA ────────────────────────────────────────────────────────────────
// Negro puro. Logo. Frase. Un botón. Nada más.

export function RefFinal({ innerRef }: { innerRef: Ref<HTMLDivElement> }) {
  return (
    <section aria-labelledby="final-t" className="relative isolate overflow-hidden bg-background">

      {/* Foto muy tenue de fondo */}
      <img
        src={heroAthlete} alt="" aria-hidden="true" loading="lazy" width={1600} height={1008}
        className="absolute inset-0 -z-20 h-full w-full object-cover object-[65%_center] opacity-10"
      />
      <div aria-hidden="true" className="absolute inset-0 -z-10 bg-background/80" />

      {/* Glow dorado centrado — luz física, no decoración */}
      <div
        aria-hidden="true"
        className="pointer-events-none absolute left-1/2 top-1/2 -z-10 h-[700px] w-[700px] -translate-x-1/2 -translate-y-1/2 rounded-full bg-[radial-gradient(closest-side,hsl(var(--primary)/0.11),transparent)] blur-3xl"
      />

      <div ref={innerRef} className="mx-auto flex min-h-[65svh] max-w-5xl flex-col items-center justify-center px-6 py-24 text-center sm:px-10">
        <BrandMark
          size={68}
          className="text-primary drop-shadow-[0_0_48px_hsl(var(--primary)/0.45)]"
          label="Autopilot"
        />

        <h2 id="final-t" className="mt-10 text-[clamp(52px,8vw,96px)] font-bold leading-[0.95] tracking-[-0.045em]">
          Deja de
          <br />
          improvisar.
        </h2>

        <p className="mt-6 text-[18px] text-foreground/40">
          Pon tu progreso en piloto automático.
        </p>

        <div className="mt-10 flex flex-wrap items-center justify-center gap-4">
          <AppLink to="/onboarding" onClick={cta("final")} className={`${pillGold} h-14 px-11 text-[16px]`}>
            Empezar gratis <ArrowRight className="h-4 w-4" />
          </AppLink>
          <AppStoreBadges size="compact" align="center" />
        </div>

        <p className="mt-5 text-[13px] text-foreground/25">Gratis para siempre · Sin tarjeta</p>
      </div>
    </section>
  );
}
