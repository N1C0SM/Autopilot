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
import PublicHeroPhone from "@/web/components/PublicHeroPhone";

const cta = (source: string) => () => { void hapticTap(); track("cta_click", { cta: "free_signup", source }); };
const price = (n: number) => Number.isInteger(n) ? String(n) : n.toFixed(2).replace(".", ",");

// ─── HERO ─────────────────────────────────────────────────────────────────────
// El producto, visible. No copy. No explicación. El tracker corriendo.

export function RefHero({ ctaRef }: { ctaRef: Ref<HTMLDivElement> }) {
  const availability = usePlanAvailability();
  const progressionCopy = availability.plus
    ? `Con ${availability.plusName}, consulta sugerencias de carga basadas en tus registros.`
    : availability.campaign
      ? "La campaña actual incluye sugerencias de progresión basadas en tus registros."
      : "Consulta tu historial y sigue tu evolución.";
  return (
    <section aria-labelledby="hero-t" className="relative isolate overflow-hidden bg-background">
      <div aria-hidden="true" className="pointer-events-none absolute left-1/2 top-0 h-[34rem] w-[min(90vw,70rem)] -translate-x-1/2 rounded-full bg-[radial-gradient(ellipse_at_top,hsl(0_0%_100%/0.055),transparent_68%)]" />
      <div className="relative mx-auto grid min-h-[min(900px,92svh)] max-w-7xl items-center gap-8 px-5 pb-16 pt-16 sm:px-8 md:grid-cols-[1.1fr_0.9fr] lg:grid-cols-[minmax(0,1.15fr)_minmax(330px,0.85fr)] lg:gap-8 lg:px-12">
        <div className="max-w-[680px]">
          <p className="type-footnote font-semibold uppercase tracking-[0.18em] text-primary">Gimnasio + calistenia · Un solo tracker</p>
          <h1 id="hero-t" className="mt-5 text-[clamp(40px,6.1vw,72px)] font-bold leading-[0.98] tracking-[-0.045em]">
            El tracker de entrenamiento híbrido: Gimnasio y Calistenia en un solo lugar.
          </h1>
          <p className="mt-6 max-w-[570px] text-[18px] leading-[28px] text-foreground/75 sm:text-[19px]">
            Registra tus series y combina pesas con calistenia en una misma rutina. {progressionCopy}
          </p>
          <div ref={ctaRef} className="mt-8 flex flex-wrap items-center gap-3">
            <AppLink to="/onboarding" onClick={cta("hero")} className={`${pillGold} h-12 px-7 text-[16px]`}>
              Empezar gratis <ArrowRight className="h-4 w-4" />
            </AppLink>
            <Link to="#demo" className={`${pillLine} h-12 px-7 text-[16px]`}>
              Ver la demo
            </Link>
          </div>
          <p className="mt-4 type-footnote text-muted-foreground">Gratis para empezar · Sin tarjeta</p>
        </div>

        <div className="relative mx-auto w-full max-w-[300px] md:max-w-[340px] md:justify-self-end">
          <div aria-hidden="true" className="pointer-events-none absolute -inset-8 rounded-full bg-[radial-gradient(ellipse_at_center,hsl(var(--primary)/0.07),transparent_68%)]" />
          <PublicHeroPhone />
        </div>
      </div>
    </section>
  );
}

// ─── PLANES ───────────────────────────────────────────────────────────────────
// Una tarjeta por plan publicado, con precio y condiciones del catálogo.

export function RefPlans({ onSelect, innerRef }: { onSelect: (plan: PlanKey) => void; innerRef: Ref<HTMLElement> }) {
  const a = usePlanAvailability();
  const gridClass = a.plans.length === 1
    ? "mx-auto grid max-w-md gap-4"
    : a.plans.length === 2
      ? "mx-auto grid max-w-4xl gap-4 sm:grid-cols-2"
      : "mx-auto grid max-w-6xl gap-4 sm:grid-cols-2 lg:grid-cols-3";

  return (
    <section id="precios" ref={innerRef} aria-labelledby="precios-t" className="scroll-mt-20 px-6 py-24 sm:px-10 sm:py-32">
      <div className="mx-auto max-w-6xl">
        <div className="mb-16 flex flex-col gap-4 sm:flex-row sm:items-end sm:justify-between">
          <h2 id="precios-t" className="text-[clamp(38px,5.5vw,64px)] font-bold leading-[1.0] tracking-[-0.04em]">
            Planes disponibles
          </h2>
          <p className="max-w-[320px] type-subhead text-muted-foreground sm:text-right">
            Catálogo y precios actuales. Si una opción no está publicada, no aparece aquí.
          </p>
        </div>

        <div className={gridClass}>
          {a.plans.map((plan) => (
            <article key={plan.key} className="flex min-w-0 flex-col rounded-[22px] bg-card p-6 sm:p-8">
              <p className="type-footnote font-semibold uppercase tracking-[0.16em] text-muted-foreground">{plan.name}</p>
              <p className="mt-2 min-h-12 type-subhead text-muted-foreground">{plan.tagline}</p>
              <div className="mt-5 flex items-baseline gap-2">
                <span className="font-figure text-[52px] font-bold leading-none tracking-[-0.03em] tabular-nums">
                  {plan.price === 0 ? "Gratis" : price(plan.price)}
                </span>
                {plan.price > 0 && <span className="type-subhead font-semibold text-muted-foreground">€/mes</span>}
              </div>
              <p className="mt-2 min-h-5 type-footnote text-muted-foreground">
                {plan.price === 0 ? "Sin tarjeta" : plan.trial_days > 0 ? `${plan.trial_days} días de prueba` : "Sin prueba"}
              </p>
              <ul className="mt-6 flex-1 space-y-3 border-t border-border/60 pt-5">
                {plan.features.map((feature) => (
                  <li key={feature} className="flex gap-3 type-subhead text-muted-foreground">
                    <Check className="mt-0.5 h-4 w-4 shrink-0 text-primary" aria-hidden="true" />{feature}
                  </li>
                ))}
                {plan.notIncluded.map((feature) => (
                  <li key={feature} className="flex gap-3 type-subhead text-muted-foreground">
                    <span aria-hidden="true" className="mt-2 h-1 w-1 shrink-0 rounded-full bg-muted-foreground" />{feature}
                  </li>
                ))}
              </ul>
              {plan.price > 0 && <p className="mt-5 type-footnote text-muted-foreground">
                {plan.trial_days > 0
                  ? `${price(plan.price)} €/mes tras la prueba. Se renueva automáticamente; cancela desde Ajustes.`
                  : `${price(plan.price)} €/mes, con renovación automática. Cancela desde Ajustes.`}
              </p>}
              <button
                type="button"
                disabled={!plan.accepting}
                onClick={() => onSelect(plan.key)}
                className={`${plan.key === "free" ? pillLine : pillGold} mt-6 h-12 w-full text-[15px] disabled:cursor-not-allowed disabled:opacity-50`}
              >
                {plan.accepting ? plan.cta : "Plazas cerradas"}
                {plan.accepting && plan.price > 0 && <ArrowRight className="h-4 w-4" />}
              </button>
            </article>
          ))}
        </div>
      </div>
    </section>
  );
}

// ─── FUNDADOR ─────────────────────────────────────────────────────────────────
// Presenta al fundador con información verificable y sin una historia biográfica inventada.

export function RefFounder() {
  return (
    <section id="historia" aria-labelledby="historia-t" className="scroll-mt-20 border-t border-border/60">
      <div className="mx-auto max-w-6xl px-6 py-24 sm:px-10 sm:py-32">
        <div className="grid gap-8 sm:grid-cols-[minmax(0,0.8fr)_minmax(0,1.2fr)] sm:items-end sm:gap-16">
          <div>
            <p className="type-title2">Nicolás San Marcos</p>
            <p className="mt-2 type-subhead text-muted-foreground">Fundador y desarrollador de Autopilot</p>
          </div>
          <div className="max-w-2xl">
            <h2 id="historia-t" className="type-title1">Una app para entrenar pesas y calistenia en la misma rutina.</h2>
            <p className="mt-4 type-body text-muted-foreground">
              Autopilot reúne la planificación, el registro de series y el seguimiento del progreso en un solo producto.
            </p>
            <Link to="/equipo" className="mt-5 inline-flex min-h-11 items-center gap-2 type-subhead font-semibold text-primary">
              Conoce al equipo <ArrowRight className="h-4 w-4" aria-hidden="true" />
            </Link>
          </div>
        </div>
      </div>
    </section>
  );
}

// ─── FINAL CTA ────────────────────────────────────────────────────────────────
// El cierre conserva el fondo adaptativo, la firma y una acción clara.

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

        <p className="mt-5 type-footnote text-muted-foreground">Gratis para siempre · Sin tarjeta</p>
      </div>
    </section>
  );
}
