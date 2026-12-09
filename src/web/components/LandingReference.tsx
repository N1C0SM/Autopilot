import { useState, type PointerEvent, type Ref } from "react";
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
import { PhoneAppBar, PhoneFrame, PhoneHome, PhoneTabBar } from "@/web/components/PublicPhone";
import { TABS } from "@/app/components/mobile/MobileTabBar";
import { PublicBasicNutrition, PublicExerciseLibraryScreen, PublicProgressScreen, PublicTrainingScreen } from "@/web/components/PublicAppScreen";

import heroAthleteImg from "@/shared/assets/landing/hero-athlete.jpg";

const cta = (source: string) => () => { void hapticTap(); track("cta_click", { cta: "free_signup", source }); };
const price = (n: number) => Number.isInteger(n) ? String(n) : n.toFixed(2).replace(".", ",");

// ─── HERO ─────────────────────────────────────────────────────────────────────
// Composición editorial: propuesta clara a la izquierda; la pantalla «Hoy» de iOS en volumen a la derecha.

export function RefHero({ ctaRef }: { ctaRef: Ref<HTMLDivElement> }) {
  const plans = usePlanAvailability();
  const [previewTab, setPreviewTab] = useState("home");
  const resetTilt = (event: PointerEvent<HTMLDivElement>) => {
    event.currentTarget.style.setProperty("--phone-rotate-y", "-7deg");
    event.currentTarget.style.setProperty("--phone-rotate-x", "1deg");
  };
  const tiltPhone = (event: PointerEvent<HTMLDivElement>) => {
    if (event.pointerType !== "mouse") return;
    const box = event.currentTarget.getBoundingClientRect();
    const x = (event.clientX - box.left) / box.width - 0.5;
    const y = (event.clientY - box.top) / box.height - 0.5;
    event.currentTarget.style.setProperty("--phone-rotate-y", `${-7 + x * 8}deg`);
    event.currentTarget.style.setProperty("--phone-rotate-x", `${1 - y * 5}deg`);
  };
  return (
    <section aria-labelledby="hero-t" className="relative isolate overflow-hidden bg-background">
      <div className="mx-auto grid max-w-[1600px] lg:min-h-[min(850px,calc(100svh-4rem))] lg:grid-cols-[minmax(0,0.92fr)_minmax(0,1.08fr)]">
        <div className="flex items-center px-5 py-12 sm:px-8 sm:py-16 lg:justify-end lg:px-12 xl:px-20">
          <div className="landing-hero-copy w-full max-w-[590px] min-w-0">
            <p className="type-kicker text-muted-foreground">Para entrenar a tu manera</p>
            <h1 id="hero-t" className="mt-5 type-display text-[clamp(48px,6.4vw,86px)] leading-[0.94] tracking-[-0.055em]">
              Gimnasio y<br /><span className="text-primary">calistenia.</span>
            </h1>
            <p className="mt-6 max-w-[430px] type-body text-muted-foreground sm:text-[19px] sm:leading-[28px]">
              Una sola rutina para pesas, barra y anillas. Registra cada serie y consulta lo que hiciste la última vez.
            </p>
            <div ref={ctaRef} className="mt-8 flex flex-wrap items-center gap-3">
              <AppLink to="/signup" onClick={cta("hero")} className={`${pillGold} h-12 rounded-full px-8 type-headline`}>
                Crear mi rutina <ArrowRight className="h-4 w-4" />
              </AppLink>
              <Link to="#funciones" className={`${pillLine} h-12 rounded-full px-7 type-headline`}>
                Ver la app
              </Link>
            </div>
            <p className="mt-4 type-footnote text-muted-foreground">Plan Free disponible · Sin tarjeta</p>
          </div>
        </div>

        <div onPointerMove={tiltPhone} onPointerLeave={resetTilt} className="landing-hero-visual relative flex h-[min(90svh,48rem)] min-h-[46rem] items-center justify-center overflow-hidden bg-card lg:h-auto lg:min-h-[min(850px,calc(100svh-4rem))]">
          <div className="landing-hero-photo absolute inset-0">
            <img src={heroAthleteImg} alt="" aria-hidden="true" loading="eager" decoding="async" className="h-full w-full object-cover object-[66%_center]" />
            <span aria-hidden="true" className="absolute inset-0 bg-black/35" />
          </div>
          <div className="landing-hero-phone relative z-10 w-[min(82%,20rem)] lg:ml-[10%]" style={{ transform: "perspective(1200px) rotateY(var(--phone-rotate-y, -7deg)) rotateX(var(--phone-rotate-x, 1deg))", transformStyle: "preserve-3d" }}>
            <PhoneFrame screenClassName="h-[44rem]">
              <PhoneAppBar avatar="A" quickMenu />
              <div className="min-h-0 flex-1 overflow-y-auto px-4 pb-24 pt-3">
                {previewTab === "home" && <PhoneHome plans={plans} name="Álex" onSession={() => setPreviewTab("workout")} />}
                {previewTab === "workout" && <><button type="button" onClick={() => setPreviewTab("home")} className="mb-3 min-h-11 type-subhead text-primary"><span aria-hidden="true">← </span>Volver a Hoy</button><PublicTrainingScreen active /></>}
                {previewTab === "library" && <PublicExerciseLibraryScreen />}
                {previewTab === "nutrition" && <PublicBasicNutrition plus={plans.plus} plusName={plans.plusName} />}
                {previewTab === "progress" && <PublicProgressScreen />}
              </div>
              {previewTab !== "workout" && <PhoneTabBar tabs={TABS} active={previewTab} onSelect={setPreviewTab} />}
            </PhoneFrame>
          </div>
          <p aria-hidden="true" className="absolute bottom-5 left-5 type-footnote font-medium text-white/85 sm:bottom-7 sm:left-7">Pantalla «Hoy» · Vista de ejemplo</p>
          <p className="sr-only">Vista de ejemplo de la app iOS: saludo, semana de entrenamiento, sesión de hoy, cifras del día y navegación inferior.</p>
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
          <h2 id="precios-t" className="type-poster text-[clamp(39px,5.1vw,63px)]">
            Free para registrar.
            <br />
            <span className="text-foreground/65">Plus para progresar.</span>
          </h2>
          <p className="max-w-[260px] text-[14px] leading-[22px] text-foreground/65 sm:text-right">
            Dos planes. Sin extras ni precios ambiguos.
          </p>
        </div>

        {/* Free apagada + Plus elevada con borde dorado completo */}
        <div className="flex flex-col gap-4 sm:flex-row sm:items-stretch lg:max-w-2xl">

          {free && (
            <div className="flex flex-1 flex-col rounded-sheet bg-card p-7 sm:p-8">
              <p className="type-kicker text-muted-foreground">{free.name}</p>
              <div className="mt-4 flex items-baseline gap-2">
                <span className="type-figure text-[51px] text-foreground">0</span>
                <span className="type-title3 text-muted-foreground">€</span>
              </div>
              <p className="mt-1 type-footnote text-muted-foreground">Para siempre</p>
              <ul className="mt-8 flex-1 space-y-3 sep-t pt-6">
                {free.features.slice(0, 5).map((f) => (
                  <li key={f} className="flex gap-3 type-subhead text-muted-foreground">
                    <Check className="mt-0.5 h-4 w-4 shrink-0 text-muted-foreground" />{f}
                  </li>
                ))}
              </ul>
              <button type="button" onClick={() => onSelect("free")} className={`${pillLine} mt-8 h-12 w-full rounded-full type-headline`}>
                Crear cuenta
              </button>
            </div>
          )}

          {plus && (
            <div className="flex flex-1 flex-col rounded-sheet bg-card p-7 sm:p-8">
              <p className="type-kicker text-muted-foreground">{plus.name}</p>
              <div className="mt-4 flex items-baseline gap-2">
                <span className="type-figure text-[58px] text-foreground">{price(plus.price)}</span>
                <span className="type-title2 text-muted-foreground">€</span>
              </div>
              <p className="mt-1 type-footnote text-muted-foreground">
                al mes{plus.trial_days > 0 ? ` · ${plus.trial_days} días de prueba` : ""}
              </p>
              <ul className="mt-8 flex-1 space-y-3 sep-t pt-6">
                {plus.features.slice(0, 5).map((f) => (
                  <li key={f} className="flex gap-3 type-subhead text-foreground">
                    <Check className="mt-0.5 h-4 w-4 shrink-0 text-muted-foreground" />{f}
                  </li>
                ))}
              </ul>
              <button type="button" onClick={() => onSelect("training")} className={`${pillGold} mt-8 h-12 w-full rounded-full type-headline`}>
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
          <p className="max-w-5xl type-poster text-[clamp(26px,3.9vw,52px)]">
            "Empecé con una barra de dominadas en casa.{" "}
            <span className="text-foreground/65">A los 14 llegué al gimnasio.</span>{" "}
            Las apps me obligaban a elegir.{" "}
            <span className="text-foreground/65">Así que me lo programé yo.</span>"
          </p>
        </blockquote>

        {/* Firma + cuerpo — tres columnas asimétricas */}
        <div className="mt-14 grid gap-10 border-t border-border/40 pt-10 sm:grid-cols-[180px_1fr_1fr] sm:items-start sm:gap-12">
          <div>
            <p className="text-[14px] font-semibold">Nicolás San Marcos</p>
            <p className="mt-1 text-[13px] text-foreground/65">Fundador · Autopilot</p>
          </div>
          <p className="text-[16px] leading-[27px] text-foreground/70">
            Autopilot nace de años entrenando calistenia y peso libre sin encontrar
            una app que los entendiera juntos. Quería un sistema que lo gestionara
            todo, adaptado a cómo entreno yo — no uno que me obligara a elegir estilo.
          </p>
          <p className="text-[16px] leading-[27px] text-foreground/70">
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
    <section aria-labelledby="final-t" className="border-t border-border/40 bg-background">
      <div ref={innerRef} className="mx-auto grid min-h-[60svh] max-w-6xl items-center gap-10 px-5 py-16 sm:px-8 sm:py-24 md:grid-cols-[1.05fr_0.95fr]">
        <div>
          <BrandMark size={42} className="text-primary" label="Autopilot" />
          <h2 id="final-t" className="mt-7 max-w-[12ch] type-display text-[clamp(38px,5.5vw,68px)] leading-[1.02] tracking-[-0.04em]">
            Tu próxima sesión empieza aquí.
          </h2>
          <p className="mt-5 max-w-xl type-body text-muted-foreground">
            Junta gimnasio y calistenia en tu plan. Registra la sesión y vuelve a ver lo que hiciste.
          </p>
          <div className="mt-8 flex flex-wrap items-center gap-4">
            <AppLink to="/onboarding" onClick={cta("final")} className={`${pillGold} h-12 rounded-full px-8 type-headline`}>
              Crear mi rutina gratis <ArrowRight className="h-4 w-4" />
            </AppLink>
            <AppStoreBadges size="compact" align="start" />
          </div>
          <p className="mt-4 type-footnote text-muted-foreground">Gratis para empezar · Sin tarjeta</p>
        </div>
        <div className="h-[min(58vh,30rem)] min-h-64 overflow-hidden rounded-sheet bg-card">
          <img src={heroAthleteImg} alt="Persona entrenando con pesas" loading="lazy" decoding="async" className="h-full w-full object-cover object-[60%_center]" />
        </div>
      </div>
    </section>
  );
}
