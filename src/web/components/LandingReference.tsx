import type { ReactNode, Ref } from "react";
import { Link } from "react-router-dom";
import { ArrowRight, Check } from "lucide-react";
import { AppLink } from "@/shared/ui/AppLink";
import { BrandMark } from "@/shared/components/ui/brand-mark";
import AppStoreBadges from "@/web/components/AppStoreBadges";
import { track } from "@/shared/lib/analytics";
import { hapticTap } from "@/shared/lib/native";
import { usePlanAvailability } from "@/shared/lib/planCatalog";
import type { PlanKey } from "@/shared/config/tiers";
import { pillGold, pillLine } from "@/web/components/LandingSections";
import { PhoneAppBar, PhoneFrame } from "@/web/components/PublicPhone";
import { PublicLiveWorkoutScreen } from "@/web/components/PublicAppScreen";

import heroAthleteImg from "@/shared/assets/landing/hero-athlete.jpg";

const cta = (source: string) => () => { void hapticTap(); track("cta_click", { cta: "free_signup", source }); };
const price = (n: number) => Number.isInteger(n) ? String(n) : n.toFixed(2).replace(".", ",");

// ─── HERO ─────────────────────────────────────────────────────────────────────
// Foto a sangre. El atleta a la derecha, luz ámbar. Texto encima del negro.

export function RefHero({ ctaRef }: { ctaRef: Ref<HTMLDivElement> }) {
  return (
    <section aria-labelledby="hero-t" className="relative isolate overflow-hidden bg-background">
      {/* Foto a sangre */}
      <img
        src={heroAthleteImg}
        alt=""
        aria-hidden="true"
        className="absolute inset-0 h-full w-full object-cover object-[70%_center]"
        fetchPriority="high"
        decoding="async"
      />
      {/* Gradiente: negro total izquierda → transparente derecha */}
      <div aria-hidden="true" className="absolute inset-0 bg-gradient-to-r from-background via-background/90 to-background/10" />
      {/* Velo inferior */}
      <div aria-hidden="true" className="absolute inset-x-0 bottom-0 h-32 bg-gradient-to-t from-background to-transparent" />

      <div className="relative mx-auto grid min-h-[min(860px,92svh)] max-w-7xl items-center gap-8 px-5 pb-12 pt-12 sm:px-8 lg:grid-cols-[minmax(0,1fr)_minmax(340px,0.85fr)] lg:gap-6 lg:px-12">
        <div className="max-w-[580px] min-w-0">
          <p className="text-[11px] font-bold uppercase tracking-[0.15em] text-primary sm:tracking-[0.2em]">Gimnasio + Calistenia · Un solo tracker</p>
          <h1 id="hero-t" className="mt-4 text-[clamp(44px,6.8vw,80px)] font-bold leading-[0.93] tracking-[-0.05em]">
            El tracker híbrido:<br />gimnasio y<br />calistenia juntos.
          </h1>
          <p className="mt-6 max-w-[480px] text-[17px] leading-[26px] text-foreground/75 sm:text-[19px] sm:leading-[27px]">
            Registra series, calcula sobrecarga progresiva y domina básicos con lastre y pesas. Sin elegir.
          </p>
          <div ref={ctaRef} className="mt-8 flex flex-wrap items-center gap-3">
            <AppLink to="/signup" onClick={cta("hero")} className={`${pillGold} h-12 px-8 text-[16px]`}>
              Empezar gratis <ArrowRight className="h-4 w-4" />
            </AppLink>
            <Link to="#funciones" className={`${pillLine} h-12 px-8 text-[16px]`}>
              Ver cómo funciona
            </Link>
          </div>
          <p className="mt-4 type-footnote text-foreground/40">Gratis para empezar · Sin tarjeta</p>
        </div>

        <div className="relative mx-auto w-full max-w-[340px] lg:justify-self-end">
          {/* Halo dorado detrás del teléfono en desktop — mismo token que RefFinal y los planes. */}
          <div
            aria-hidden="true"
            className="pointer-events-none absolute -inset-20 hidden rounded-full bg-[radial-gradient(closest-side,hsl(var(--primary)/0.13),transparent)] blur-3xl lg:block"
          />
          <PhoneFrame className="relative z-10 mx-auto max-w-[340px]" screenClassName="h-[40rem] lg:h-[46rem]">
            <PhoneAppBar avatar="A" />
            <div className="min-h-0 flex-1 overflow-hidden">
              <PublicLiveWorkoutScreen />
            </div>
          </PhoneFrame>
          <p className="sr-only">Vista de ejemplo: press inclinado con mancuernas, serie activa de 36 kg por 8 repeticiones y descanso de 1 minuto y 45 segundos.</p>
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
          <h2 id="precios-t" className="text-[clamp(42px,5.5vw,68px)] font-bold leading-[0.97] tracking-[-0.045em]">
            Free para registrar.
            <br />
            <span className="text-foreground/30">Plus para progresar.</span>
          </h2>
          <p className="max-w-[260px] text-[14px] leading-[22px] text-foreground/35 sm:text-right">
            Dos planes. Sin extras ni precios ambiguos.
          </p>
        </div>

        {/* Free apagada + Plus elevada con borde dorado completo */}
        <div className="flex flex-col gap-4 sm:flex-row sm:items-stretch lg:max-w-2xl">

          {free && (
            <div className="flex flex-1 flex-col rounded-[28px] border border-border/40 bg-card/50 p-8">
              <p className="text-[11px] font-bold uppercase tracking-[0.18em] text-foreground/30">{free.name}</p>
              <div className="mt-4 flex items-baseline gap-2">
                <span className="font-figure text-[64px] font-bold leading-none tracking-[-0.03em] tabular-nums">0</span>
                <span className="text-[20px] font-semibold text-foreground/35">€</span>
              </div>
              <p className="mt-1 text-[13px] text-foreground/30">Para siempre</p>
              <ul className="mt-8 flex-1 space-y-3 border-t border-border/30 pt-6">
                {free.features.slice(0, 5).map((f) => (
                  <li key={f} className="flex gap-3 text-[14px] text-foreground/50">
                    <Check className="mt-0.5 h-4 w-4 shrink-0 text-foreground/30" />{f}
                  </li>
                ))}
              </ul>
              <button type="button" onClick={() => onSelect("free")} className={`${pillLine} mt-8 h-12 w-full text-[15px] opacity-60`}>
                Crear cuenta
              </button>
            </div>
          )}

          {plus && (
            <div className="relative flex flex-1 flex-col rounded-[28px] border border-primary/40 bg-card p-8 shadow-[0_0_0_1px_hsl(var(--primary)/0.12),0_20px_60px_-20px_hsl(var(--primary)/0.2)]">
              {/* Halo dorado detrás — sutil */}
              <div aria-hidden="true" className="pointer-events-none absolute inset-0 rounded-[28px] bg-[radial-gradient(ellipse_at_top,hsl(var(--primary)/0.06),transparent_60%)]" />
              <p className="relative text-[11px] font-bold uppercase tracking-[0.18em] text-primary">{plus.name}</p>
              <div className="relative mt-4 flex items-baseline gap-2">
                <span className="font-figure text-[72px] font-bold leading-none tracking-[-0.03em] tabular-nums">{price(plus.price)}</span>
                <span className="text-[22px] font-semibold text-foreground/40">€</span>
              </div>
              <p className="relative mt-1 text-[13px] text-foreground/50">
                al mes{plus.trial_days > 0 ? ` · ${plus.trial_days} días de prueba` : ""}
              </p>
              <ul className="relative mt-8 flex-1 space-y-3 border-t border-border/40 pt-6">
                {plus.features.slice(0, 5).map((f) => (
                  <li key={f} className="flex gap-3 text-[14px] text-foreground/80">
                    <Check className="mt-0.5 h-4 w-4 shrink-0 text-primary" />{f}
                  </li>
                ))}
              </ul>
              <button type="button" onClick={() => onSelect("training")} className={`${pillGold} relative mt-8 h-12 w-full text-[15px]`}>
                Probar {plus.name} <ArrowRight className="h-4 w-4" />
              </button>
            </div>
          )}
        </div>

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

        <h2 id="final-t" className="mt-10 text-[clamp(42px,7vw,72px)] font-bold leading-[0.98] tracking-[-0.04em]">
          Registra tu próxima sesión.
        </h2>

        <p className="mt-6 max-w-xl text-[18px] text-foreground/65">
          Empieza gratis. Guarda tus series y consulta cómo avanzas.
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
