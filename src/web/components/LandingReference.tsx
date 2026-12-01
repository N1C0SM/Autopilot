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
import heroAthlete from "@/shared/assets/landing/hero-athlete.jpg";

const cta = (source: string) => () => { void hapticTap(); track("cta_click", { cta: "free_signup", source }); };
const price = (n: number) => Number.isInteger(n) ? String(n) : n.toFixed(2).replace(".", ",");

const HERO_TABS = [
  { key: "home",      label: "Hoy",        icon: House },
  { key: "library",   label: "Ejercicios", icon: Dumbbell },
  { key: "nutrition", label: "Nutrición",  icon: NutritionIcon },
  { key: "progress",  label: "Progreso",   icon: TrendingUp },
] as const;

// ─── HERO ─────────────────────────────────────────────────────────────────────
// Tipografía como arma. La app flota a la derecha sin marco.

export function RefHero({ ctaRef }: { ctaRef: Ref<HTMLDivElement> }) {
  const plans = usePlanAvailability();
  return (
    <section aria-labelledby="hero-t" className="relative isolate min-h-[100svh] overflow-hidden">

      {/* Fondo: foto real del atleta, fade izquierda */}
      <img
        src={heroAthlete} alt="" aria-hidden="true" width={1600} height={1008}
        {...({ fetchpriority: "high" } as Record<string, string>)}
        className="absolute inset-0 -z-10 h-full w-full object-cover object-[70%_20%] opacity-30 sm:opacity-50"
      />
      <div aria-hidden="true" className="absolute inset-0 -z-10 bg-gradient-to-r from-background via-background/80 to-transparent" />
      <div aria-hidden="true" className="absolute inset-0 -z-10 bg-gradient-to-t from-background via-transparent to-transparent" />

      {/* Glow dorado tenue — detrás del texto, no de la app */}
      <div aria-hidden="true" className="pointer-events-none absolute -left-40 top-20 -z-10 h-[500px] w-[500px] rounded-full bg-[radial-gradient(closest-side,hsl(var(--primary)/0.12),transparent)] blur-3xl" />

      <div className="relative mx-auto flex min-h-[100svh] max-w-[1400px] items-center px-6 pb-24 pt-20 sm:px-10 lg:px-16">
        <div className="grid w-full items-center gap-16 lg:grid-cols-[1fr_480px]">

          {/* Izquierda — el texto es el diseño */}
          <div className="max-w-[680px]">
            <p className="text-[11px] font-bold uppercase tracking-[0.22em] text-primary/80">
              Entrenamiento · Nutrición · Progreso
            </p>

            {/* Título monolítico. Nada de span de colores en medio de la frase. */}
            <h1 id="hero-t" className="mt-6 text-[clamp(52px,8vw,96px)] font-bold leading-[0.95] tracking-[-0.045em]">
              Gimnasio
              <br />
              y calistenia.
              <br />
              <span className="text-primary">Un solo plan.</span>
            </h1>

            <p className="mt-7 max-w-[500px] text-[18px] leading-[28px] text-foreground/65 sm:text-[20px]">
              Autopilot combina fuerza libre y peso corporal en un plan adaptado a tu progreso real.
              Sin elegir. Sin improvisar.
            </p>

            <div ref={ctaRef} className="mt-10 flex flex-wrap items-center gap-3">
              <AppLink to="/onboarding" onClick={cta("hero")} className={`${pillGold} h-14 px-10 text-[16px]`}>
                Empezar gratis <ArrowRight className="h-4 w-4" />
              </AppLink>
              <AppStoreBadges size="compact" />
            </div>
            <p className="mt-4 text-[13px] text-foreground/40">Sin tarjeta · Gratis para siempre</p>
          </div>

          {/* Derecha — UI a escala real, sin carcasa */}
          <div aria-hidden="true" className="pointer-events-none hidden select-none lg:block">
            <div className="relative">
              <div className="absolute -inset-8 rounded-[40px] bg-[radial-gradient(ellipse_at_60%_40%,hsl(var(--primary)/0.12),transparent_70%)] blur-2xl" />
              <div className="relative rounded-[28px] bg-card/80 p-5 shadow-[0_32px_80px_-16px_rgba(0,0,0,0.7)] ring-1 ring-white/5 backdrop-blur-sm">
                <PhoneHome plans={plans} name="Alex" />
              </div>
            </div>
          </div>

          {/* Mobile: teléfono compacto */}
          <div aria-hidden="true" className="pointer-events-none mx-auto w-full max-w-[280px] select-none lg:hidden">
            <PhoneFrame screenClassName="h-[36rem]">
              <PhoneAppBar avatar="A" />
              <div className="min-h-0 flex-1 overflow-hidden px-4 pb-24 pt-3">
                <PhoneHome plans={plans} name="Alex" heading />
              </div>
              <PhoneTabBar tabs={HERO_TABS} active="home" onSelect={() => undefined} disabled />
            </PhoneFrame>
          </div>
        </div>
      </div>
    </section>
  );
}

// ─── PLANES ───────────────────────────────────────────────────────────────────
// Dos superficies de titanio. Sin jerarquía de marketing, solo los datos.

export function RefPlans({ onSelect, innerRef }: { onSelect: (plan: PlanKey) => void; innerRef: Ref<HTMLElement> }) {
  const a = usePlanAvailability();
  const free = a.plans.find((p) => p.key === "free");
  const plus = a.plus ? a.plans.find((p) => p.key === "training") : undefined;

  return (
    <section id="precios" ref={innerRef} aria-labelledby="precios-t" className="scroll-mt-20 px-6 py-24 sm:px-10 sm:py-32">
      <div className="mx-auto max-w-6xl">

        {/* Cabecera editorial — asimétrica, no centrada */}
        <div className="mb-16 grid gap-8 lg:grid-cols-[1fr_auto] lg:items-end">
          <div>
            <h2 id="precios-t" className="text-[clamp(40px,6vw,72px)] font-bold leading-[1.0] tracking-[-0.04em]">
              Empieza gratis.
              <br />
              <span className="text-foreground/40">Decide después.</span>
            </h2>
          </div>
          <p className="max-w-[320px] text-[16px] leading-[25px] text-foreground/50 lg:text-right">
            Sin compromiso ni fecha límite. Cuando veas el progreso, ya sabrás.
          </p>
        </div>

        {/* Las cards — anchura máxima 2xl, alineadas a la izquierda */}
        <div className="grid gap-px sm:grid-cols-2 lg:max-w-2xl">

          {free && (
            <div className="flex flex-col rounded-l-[28px] rounded-r-[4px] bg-card p-8 sm:rounded-r-[4px]">
              <div className="mb-auto">
                <p className="text-[11px] font-bold uppercase tracking-[0.18em] text-foreground/40">{free.name}</p>
                {/* Precio monolítico en Big Shoulders */}
                <p className="mt-4 font-figure text-[64px] font-bold leading-none tracking-[-0.03em] tabular-nums">
                  0 <span className="text-[28px] font-semibold text-foreground/50">€</span>
                </p>
                <p className="mt-1 text-[13px] text-foreground/40">Para siempre</p>
                <ul className="mt-8 space-y-3 border-t border-border/50 pt-6">
                  {free.features.slice(0, 5).map((f) => (
                    <li key={f} className="flex gap-3 text-[14px] text-foreground/70">
                      <Check className="mt-0.5 h-4 w-4 shrink-0 text-primary" />{f}
                    </li>
                  ))}
                </ul>
              </div>
              <button type="button" onClick={() => onSelect("free")} className={`${pillLine} mt-8 h-12 w-full text-[15px]`}>
                Crear cuenta
              </button>
            </div>
          )}

          {plus && (
            <div className="relative flex flex-col rounded-l-[4px] rounded-r-[28px] bg-card p-8 sm:rounded-l-[4px]">
              {/* Línea dorada de 2px arriba — el único ornamento */}
              <div aria-hidden="true" className="absolute inset-x-0 top-0 h-[2px] rounded-t-[4px] bg-gradient-to-r from-primary/80 via-primary to-primary/80" />
              <div className="mb-auto">
                <p className="text-[11px] font-bold uppercase tracking-[0.18em] text-primary">{plus.name}</p>
                <p className="mt-4 font-figure text-[64px] font-bold leading-none tracking-[-0.03em] tabular-nums">
                  {price(plus.price)} <span className="text-[28px] font-semibold text-foreground/50">€</span>
                </p>
                <p className="mt-1 text-[13px] text-foreground/40">al mes · 7 días gratis</p>
                <ul className="mt-8 space-y-3 border-t border-border/50 pt-6">
                  {plus.features.slice(0, 5).map((f) => (
                    <li key={f} className="flex gap-3 text-[14px] text-foreground/70">
                      <Check className="mt-0.5 h-4 w-4 shrink-0 text-primary" />{f}
                    </li>
                  ))}
                </ul>
              </div>
              <button type="button" onClick={() => onSelect("training")} className={`${pillGold} mt-8 h-12 w-full text-[15px]`}>
                Probar {plus.name} <ArrowRight className="h-4 w-4" />
              </button>
            </div>
          )}
        </div>

        <p className="mt-8">
          <Link to="/planes" className="text-[13px] text-foreground/40 underline-offset-4 hover:text-foreground/70 hover:underline">
            Comparativa completa →
          </Link>
        </p>
      </div>
    </section>
  );
}

// ─── FUNDADOR ─────────────────────────────────────────────────────────────────
// No hay foto. No hay avatar. No hay ficha de LinkedIn.
// El texto es el protagonista.

export function RefFounder() {
  return (
    <section id="historia" aria-labelledby="historia-t" className="scroll-mt-20 overflow-hidden border-t border-border/50">
      <div className="mx-auto max-w-6xl px-6 py-24 sm:px-10 sm:py-32">

        {/* La cita primero — ocupa casi toda la pantalla */}
        <blockquote id="historia-t" className="max-w-4xl">
          <p className="text-[clamp(24px,4.5vw,48px)] font-bold leading-[1.15] tracking-[-0.03em] text-foreground/90">
            "Empecé con una barra de dominadas en casa.
            A los 14 llegué al gimnasio.
            Las apps me obligaban a elegir entre los dos mundos.
            <span className="text-foreground/40"> Así que me lo programé yo.</span>"
          </p>
        </blockquote>

        {/* Firma + cuerpo en dos columnas debajo */}
        <div className="mt-12 grid gap-10 border-t border-border/40 pt-10 sm:grid-cols-[auto_1fr_1fr] sm:items-start sm:gap-16">
          <p className="text-[13px] text-foreground/40 sm:mt-1">
            — Nicolás San Marcos<br />Fundador, Autopilot
          </p>
          <p className="text-[16px] leading-[26px] text-foreground/55">
            Autopilot nace de años entrenando calistenia y peso libre sin encontrar
            una app que los entendiera juntos. No quería elegir:
            quería un sistema que lo gestionara todo, adaptado a cómo
            entreno yo.
          </p>
          <p className="text-[16px] leading-[26px] text-foreground/55">
            Aprendí a programar para construirla. Hoy es la herramienta
            que yo mismo uso cada día y que llevo mejorando desde entonces.
            Un producto, una persona detrás.
          </p>
        </div>
      </div>
    </section>
  );
}

// ─── FINAL CTA ────────────────────────────────────────────────────────────────
// Negro puro. El logo grande. Una frase. Un botón.

export function RefFinal({ innerRef }: { innerRef: Ref<HTMLDivElement> }) {
  return (
    <section aria-labelledby="final-t" className="relative isolate overflow-hidden">
      <img
        src={heroAthlete} alt="" aria-hidden="true" loading="lazy" width={1600} height={1008}
        className="absolute inset-0 -z-20 h-full w-full object-cover object-[65%_center] opacity-15"
      />
      <div aria-hidden="true" className="absolute inset-0 -z-10 bg-background/85" />

      {/* Glow dorado centrado — no como decoración, como luz física */}
      <div aria-hidden="true" className="pointer-events-none absolute left-1/2 top-1/2 -z-10 h-[800px] w-[800px] -translate-x-1/2 -translate-y-1/2 rounded-full bg-[radial-gradient(closest-side,hsl(var(--primary)/0.14),transparent)] blur-3xl" />

      <div ref={innerRef} className="mx-auto flex min-h-[60svh] max-w-5xl flex-col items-center justify-center px-6 py-24 text-center sm:px-10">

        <BrandMark size={64} className="text-primary" label="Autopilot" />

        <h2 id="final-t" className="mt-10 text-[clamp(48px,8vw,96px)] font-bold leading-[0.97] tracking-[-0.045em]">
          Deja de<br />improvisar.
        </h2>

        <p className="mt-6 text-[18px] text-foreground/50">
          Pon tu progreso en piloto automático.
        </p>

        <div className="mt-10 flex flex-wrap items-center justify-center gap-4">
          <AppLink to="/onboarding" onClick={cta("final")} className={`${pillGold} h-14 px-10 text-[16px]`}>
            Empezar gratis <ArrowRight className="h-4 w-4" />
          </AppLink>
          <AppStoreBadges size="compact" align="center" />
        </div>

        <p className="mt-5 text-[13px] text-foreground/30">Gratis para siempre · Sin tarjeta</p>
      </div>
    </section>
  );
}
