import type { ReactNode, Ref } from "react";
import { Link } from "react-router-dom";
import {
  ArrowRight,
  BarChart3,
  Check,
  Dumbbell,
  House,
  Utensils,
  Apple as NutritionIcon,
  TrendingUp,
} from "lucide-react";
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

const cta = (source: string) => () => {
  void hapticTap();
  track("cta_click", { cta: "free_signup", source });
};

/** Micro-label dorado en versalitas. */
const Eyebrow = ({ children }: { children: ReactNode }) => (
  <p className="text-[10px] font-bold uppercase tracking-[0.2em] text-primary">{children}</p>
);

/** Halo de luz dorada volumétrica. */
const Glow = ({ className = "" }: { className?: string }) => (
  <div
    aria-hidden="true"
    className={`pointer-events-none absolute rounded-full bg-[radial-gradient(closest-side,hsl(var(--primary)/0.18),hsl(var(--primary)/0.06)_55%,transparent)] blur-3xl ${className}`}
  />
);

const price = (n: number) =>
  Number.isInteger(n) ? String(n) : n.toFixed(2).replace(".", ",");

// ─── Hero tabs (same as before) ───────────────────────────────────────────────

const HERO_TABS = [
  { key: "home", label: "Hoy", icon: House },
  { key: "library", label: "Ejercicios", icon: Dumbbell },
  { key: "nutrition", label: "Nutrición", icon: NutritionIcon },
  { key: "progress", label: "Progreso", icon: TrendingUp },
] as const;

// ─── HERO ────────────────────────────────────────────────────────────────────

export function RefHero({ ctaRef }: { ctaRef: Ref<HTMLDivElement> }) {
  const plans = usePlanAvailability();

  return (
    <section
      aria-labelledby="hero-t"
      className="relative isolate overflow-hidden px-5 pb-20 pt-16 sm:px-8 lg:pb-28 lg:pt-24"
    >
      {/* Background photo, heavily darkened on mobile, partial on desktop */}
      <img
        src={heroAthlete}
        alt=""
        aria-hidden="true"
        width={1600}
        height={1008}
        {...({ fetchpriority: "high" } as Record<string, string>)}
        className="absolute inset-0 -z-10 h-full w-full object-cover object-[65%_center] opacity-20 lg:opacity-0"
      />
      <img
        src={heroAthlete}
        alt=""
        aria-hidden="true"
        width={1600}
        height={1008}
        className="absolute inset-y-0 right-0 -z-10 hidden h-full w-[52%] object-cover object-[72%_center] opacity-70 lg:block"
      />
      <div
        aria-hidden="true"
        className="absolute inset-y-0 right-0 -z-10 hidden w-[52%] bg-gradient-to-r from-background via-background/60 to-transparent lg:block"
      />
      <div
        aria-hidden="true"
        className="absolute inset-x-0 bottom-0 -z-10 h-40 bg-gradient-to-t from-background to-transparent"
      />

      {/* Subtle gold glow top-left */}
      <Glow className="-left-32 -top-32 h-[600px] w-[600px]" />

      <div className="relative mx-auto grid max-w-6xl items-center gap-14 lg:grid-cols-[1.1fr_0.9fr]">
        {/* Left — editorial title */}
        <div>
          <Eyebrow>Fuerza · Calistenia · Nutrición</Eyebrow>

          <h1
            id="hero-t"
            className="mt-5 text-[64px] font-bold leading-[0.97] tracking-[-0.045em] sm:text-[88px] lg:text-[96px]"
          >
            ENTRENA
            <br />
            <span className="text-primary">CON</span>
            <br />
            LÓGICA.
          </h1>

          <p className="mt-6 max-w-[480px] text-[18px] leading-[27px] text-foreground/75 sm:text-[20px] sm:leading-[30px]">
            Planifica tu entrenamiento, registra cada serie y sigue tu progreso
            desde una app hecha para entrenar a tu manera.
          </p>

          <div ref={ctaRef} className="mt-8 flex flex-wrap items-center gap-3">
            <AppLink
              to="/onboarding"
              onClick={cta("hero")}
              className={`${pillGold} h-14 px-9 text-[16px]`}
            >
              Empezar gratis <ArrowRight className="h-4 w-4" />
            </AppLink>
            <AppStoreBadges size="compact" />
          </div>

          <p className="mt-4 text-[13px] text-muted-foreground">
            Gratis para empezar · Sin tarjeta
          </p>

          <ul className="mt-8 flex max-w-[520px] flex-wrap gap-x-6 gap-y-3 border-t border-border pt-6 text-[13px] text-muted-foreground">
            {[
              [Dumbbell, "Planifica tu entrenamiento"],
              [Utensils, "Controla tu nutrición"],
              [BarChart3, "Sigue tu progreso"],
            ].map(([I, t]) => {
              const Icon = I as typeof Dumbbell;
              return (
                <li key={t as string} className="flex items-center gap-2">
                  <Icon className="h-4 w-4 text-foreground/60" strokeWidth={1.5} />
                  {t as string}
                </li>
              );
            })}
          </ul>
        </div>

        {/* Right — floating today card at real scale (no phone shell) */}
        <div
          aria-hidden="true"
          className="pointer-events-none hidden select-none lg:block"
        >
          <div className="relative">
            {/* Soft glow behind the card */}
            <div className="absolute -inset-10 rounded-[48px] bg-[radial-gradient(ellipse_at_center,hsl(var(--primary)/0.10),transparent_70%)] blur-2xl" />
            <div className="relative mx-auto w-full max-w-[360px] rounded-[28px] bg-card p-5 shadow-[0_40px_80px_-20px_hsl(0_0%_0%/0.6)]">
              <PhoneHome plans={plans} name="Alex" />
            </div>
          </div>
        </div>

        {/* Mobile: a compact phone frame for smaller screens */}
        <div
          aria-hidden="true"
          className="pointer-events-none mx-auto w-full max-w-[300px] select-none lg:hidden"
        >
          <div className="mx-auto h-[520px] w-[260px] origin-top scale-[0.9]">
            <PhoneFrame screenClassName="h-[44rem]">
              <PhoneAppBar avatar="A" />
              <div className="min-h-0 flex-1 overflow-hidden px-4 pb-24 pt-3">
                <PhoneHome plans={plans} name="Alex" heading />
              </div>
              <PhoneTabBar
                tabs={HERO_TABS}
                active="home"
                onSelect={() => undefined}
                disabled
              />
            </PhoneFrame>
          </div>
        </div>
      </div>
    </section>
  );
}

// ─── PLANS ───────────────────────────────────────────────────────────────────

export function RefPlans({
  onSelect,
  innerRef,
}: {
  onSelect: (plan: PlanKey) => void;
  innerRef: Ref<HTMLElement>;
}) {
  const a = usePlanAvailability();
  const free = a.plans.find((p) => p.key === "free");
  const plus = a.plus ? a.plans.find((p) => p.key === "training") : undefined;

  return (
    <section
      id="precios"
      ref={innerRef}
      aria-labelledby="precios-t"
      className="relative scroll-mt-20 px-5 py-20 sm:px-8"
    >
      <div className="mx-auto max-w-6xl">
        <div className="mb-12">
          <Eyebrow>Planes</Eyebrow>
          <h2
            id="precios-t"
            className="mt-4 text-[42px] font-bold leading-[1.04] tracking-[-0.04em] sm:text-[56px]"
          >
            Empieza gratis.
            <br />
            Decide después.
          </h2>
          <p className="mt-4 text-[17px] leading-[26px] text-muted-foreground">
            Sin compromiso. Mejora tu rutina, tu alimentación y tu progreso.
          </p>
        </div>

        <div className="grid gap-5 sm:grid-cols-2 sm:items-stretch lg:max-w-2xl">
          {/* Free plan */}
          {free && (
            <div className="flex flex-col rounded-[28px] border border-border bg-card p-8">
              <p className="text-[10px] font-bold uppercase tracking-[0.2em] text-muted-foreground">
                {free.name}
              </p>
              <p className="mt-3 font-figure text-[52px] font-bold leading-none tracking-[-0.04em] tabular-nums">
                {price(free.price)}{" "}
                <span className="text-[22px] font-semibold">€</span>
              </p>
              <p className="mt-1 text-[13px] text-muted-foreground">
                Para siempre
              </p>
              <ul className="mt-6 flex-1 space-y-2.5 border-t border-border pt-5">
                {free.features.slice(0, 5).map((f) => (
                  <li key={f} className="flex gap-3 text-[14px] text-foreground/80">
                    <Check className="mt-0.5 h-4 w-4 shrink-0 text-primary" />
                    {f}
                  </li>
                ))}
              </ul>
              <button
                type="button"
                onClick={() => onSelect("free")}
                className={`${pillLine} mt-7 h-12 w-full text-[15px]`}
              >
                Crear cuenta gratis
              </button>
            </div>
          )}

          {/* Plus plan */}
          {plus && (
            <div className="relative flex flex-col rounded-[28px] border border-border bg-card p-8 ring-1 ring-primary/40">
              {/* Gold top line */}
              <div
                aria-hidden="true"
                className="absolute inset-x-0 top-0 h-[2px] rounded-t-[28px] bg-primary"
              />
              <p className="text-[10px] font-bold uppercase tracking-[0.2em] text-primary">
                {plus.name}
              </p>
              <p className="mt-3 font-figure text-[52px] font-bold leading-none tracking-[-0.04em] tabular-nums">
                {price(plus.price)}{" "}
                <span className="text-[22px] font-semibold">€</span>
              </p>
              <p className="mt-1 text-[13px] text-muted-foreground">
                al mes · 7 días gratis
              </p>
              <ul className="mt-6 flex-1 space-y-2.5 border-t border-border pt-5">
                {plus.features.slice(0, 5).map((f) => (
                  <li key={f} className="flex gap-3 text-[14px] text-foreground/80">
                    <Check className="mt-0.5 h-4 w-4 shrink-0 text-primary" />
                    {f}
                  </li>
                ))}
              </ul>
              <button
                type="button"
                onClick={() => onSelect("training")}
                className={`${pillGold} mt-7 h-12 w-full text-[15px]`}
              >
                Probar {plus.name} <ArrowRight className="h-4 w-4" />
              </button>
            </div>
          )}
        </div>

        <p className="mt-7">
          <Link
            to="/planes"
            className="text-[14px] font-medium text-primary active:opacity-60"
          >
            Ver la comparativa completa →
          </Link>
        </p>
      </div>
    </section>
  );
}

// ─── FOUNDER ─────────────────────────────────────────────────────────────────

export function RefFounder() {
  return (
    <section
      id="historia"
      aria-labelledby="historia-t"
      className="scroll-mt-20 border-t border-border px-5 py-20 sm:px-8 sm:py-28"
    >
      <div className="mx-auto max-w-6xl">
        <Eyebrow>Fundador</Eyebrow>

        {/* Pull-quote */}
        <blockquote
          id="historia-t"
          className="mt-8 max-w-4xl text-[28px] font-bold leading-[1.15] tracking-[-0.025em] sm:text-[36px] lg:text-[42px]"
        >
          "Empecé con una barra de dominadas en casa. A los 14 llegué al
          gimnasio. Las apps me obligaban a elegir entre los dos mundos.
          Así que me lo programé yo."
        </blockquote>

        <div className="mt-10 grid gap-8 border-t border-border pt-10 sm:grid-cols-2 sm:gap-16">
          <p className="text-[16px] leading-[26px] text-muted-foreground">
            Autopilot nace de años entrenando calistenia y peso libre sin
            encontrar una app que los entendiera juntos. No quería elegir:
            quería un sistema que lo gestionara todo, adaptado a cómo
            entreno yo.
          </p>
          <p className="text-[16px] leading-[26px] text-muted-foreground">
            Aprendí a programar para construirla. Hoy es la herramienta que
            yo mismo uso cada día — y la que llevo mejorando desde entonces.
            Un producto, una persona detrás.
          </p>
        </div>

        <p className="mt-8 text-[13px] text-muted-foreground">
          — Nicolás San Marcos, fundador de Autopilot
        </p>
      </div>
    </section>
  );
}

// ─── FINAL CTA ────────────────────────────────────────────────────────────────

export function RefFinal({ innerRef }: { innerRef: Ref<HTMLDivElement> }) {
  return (
    <section
      aria-labelledby="final-t"
      className="relative isolate overflow-hidden px-5 py-24 sm:px-8 sm:py-32"
    >
      {/* Background photo, heavily darkened */}
      <img
        src={heroAthlete}
        alt=""
        aria-hidden="true"
        loading="lazy"
        width={1600}
        height={1008}
        className="absolute inset-0 -z-20 h-full w-full object-cover object-[65%_center] opacity-25"
      />
      <div
        aria-hidden="true"
        className="absolute inset-0 -z-10 bg-background/70"
      />
      <div
        aria-hidden="true"
        className="absolute inset-x-0 top-0 -z-10 h-32 bg-gradient-to-b from-background to-transparent"
      />
      <div
        aria-hidden="true"
        className="absolute inset-x-0 bottom-0 -z-10 h-32 bg-gradient-to-t from-background to-transparent"
      />

      {/* Golden volumetric glow behind the mark */}
      <Glow className="left-1/2 top-1/2 h-[640px] w-[640px] -translate-x-1/2 -translate-y-1/2" />

      <div ref={innerRef} className="relative mx-auto max-w-4xl text-center">
        <BrandMark
          size={72}
          className="mx-auto text-primary drop-shadow-[0_0_40px_hsl(var(--primary)/0.5)]"
          label="Autopilot"
        />

        <h2
          id="final-t"
          className="mt-8 text-[52px] font-bold leading-[1.0] tracking-[-0.045em] sm:text-[72px] lg:text-[88px]"
        >
          Deja de
          <br />
          improvisar.
        </h2>

        <p className="mt-5 text-[18px] leading-[27px] text-foreground/70">
          Pon tu progreso en piloto automático.
        </p>

        <div className="mt-9 flex flex-wrap items-center justify-center gap-4">
          <AppLink
            to="/onboarding"
            onClick={cta("final")}
            className={`${pillGold} h-14 px-10 text-[16px]`}
          >
            Empezar gratis <ArrowRight className="h-4 w-4" />
          </AppLink>
          <AppStoreBadges size="compact" align="center" />
        </div>

        <p className="mt-5 text-[13px] text-muted-foreground">
          Gratis para siempre · Sin tarjeta
        </p>
      </div>
    </section>
  );
}
