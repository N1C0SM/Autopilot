import { useState, type PointerEvent, type Ref } from "react";
import { Link } from "react-router-dom";
import { ArrowRight, Check, X } from "lucide-react";
import { AppLink } from "@/shared/ui/AppLink";
import { BrandMark } from "@/shared/components/ui/brand-mark";
import AppStoreBadges from "@/web/components/AppStoreBadges";
import { track } from "@/shared/lib/analytics";
import { hapticTap } from "@/shared/lib/native";
import { perDayAnchor, usePlanAvailability } from "@/shared/lib/planCatalog";
import type { PlanKey } from "@/shared/config/tiers";
import { pillGold, pillLine } from "@/web/components/LandingSections";
import { PhoneAppBar, PhoneFrame, PhoneHome, PhoneTabBar } from "@/web/components/PublicPhone";
import { TABS } from "@/app/components/mobile/MobileTabBar";
import heroAthleteImg from "@/shared/assets/landing/hero-athlete.jpg";
import finalCoverImg from "@/shared/assets/academy/fases-de-la-repeticion.jpg";
import { PublicBasicNutrition, PublicExerciseLibraryScreen, PublicProgressScreen, PublicTrainingScreen } from "@/web/components/PublicAppScreen";


const cta = (source: string) => () => { void hapticTap(); track("cta_click", { cta: "free_signup", source }); };
const price = (n: number) => Number.isInteger(n) ? String(n) : n.toFixed(2).replace(".", ",");

// ─── HERO ─────────────────────────────────────────────────────────────────────
// Composición editorial: propuesta clara a la izquierda; la pantalla «Hoy» de iOS en volumen a la derecha.

export function RefHero({ ctaRef }: { ctaRef: Ref<HTMLDivElement> }) {
  const plans = usePlanAvailability();
  const [previewTab, setPreviewTab] = useState("home");
  const resetTilt = (event: PointerEvent<HTMLDivElement>) => {
    event.currentTarget.style.setProperty("--phone-rotate-y", "0deg");
    event.currentTarget.style.setProperty("--phone-rotate-x", "0deg");
  };
  const tiltPhone = (event: PointerEvent<HTMLDivElement>) => {
    if (event.pointerType !== "mouse") return;
    const box = event.currentTarget.getBoundingClientRect();
    const x = (event.clientX - box.left) / box.width - 0.5;
    const y = (event.clientY - box.top) / box.height - 0.5;
    event.currentTarget.style.setProperty("--phone-rotate-y", `${x * 6}deg`);
    event.currentTarget.style.setProperty("--phone-rotate-x", `${-y * 4}deg`);
  };
  return (
    <section aria-labelledby="hero-t" className="relative isolate overflow-hidden bg-background">
      <div aria-hidden="true" className="pointer-events-none absolute inset-x-0 bottom-0 top-[28rem] z-0 overflow-hidden lg:inset-y-0 lg:left-[38%] lg:top-0">
        <img src={heroAthleteImg} alt="" className="h-full w-full object-cover object-[68%_center] opacity-80" />
        <div className="absolute inset-0 bg-[linear-gradient(to_right,hsl(var(--background))_0%,hsl(var(--background)/0.8)_24%,transparent_78%),linear-gradient(to_top,hsl(var(--background))_0%,transparent_46%)]" />
      </div>
      {/* Como una página de producto de Apple: titular enorme, dos acciones y el producto. En el móvil, el
          iPhone debajo; en el ordenador (Mac), texto a la izquierda y el iPhone a la derecha, todo dentro
          de la primera pantalla. */}
      <div className="relative z-10 mx-auto lg:grid lg:min-h-[calc(100svh-4rem)] lg:max-w-[1240px] lg:grid-cols-[minmax(0,1fr)_auto] lg:items-center lg:gap-16 lg:px-10 xl:gap-24">
      <div className="landing-hero-copy mx-auto max-w-[980px] px-6 pt-16 text-center sm:pt-24 lg:mx-0 lg:px-0 lg:pt-0 lg:text-left">
        <p className="type-kicker text-muted-foreground">Entrenamiento híbrido</p>
        <h1 id="hero-t" className="mt-3 text-[clamp(48px,7vw,88px)] font-semibold leading-[0.98] tracking-[-0.05em]">
          Una rutina para <span className="block text-foreground/65">gimnasio y calistenia.</span>
        </h1>
        <p className="mx-auto mt-6 max-w-[620px] text-[18px] leading-[1.5] text-muted-foreground sm:text-[21px] lg:mx-0 lg:max-w-[500px]">
          Pesas, barra y anillas en el mismo plan. Registra cada serie y consulta lo que hiciste la última vez.
        </p>
        <div ref={ctaRef} className="mt-9 flex flex-wrap items-center justify-center gap-x-7 gap-y-4 lg:justify-start">
          <AppLink to="/signup" onClick={cta("hero")} className={`${pillGold} h-12 rounded-full px-8 text-[17px] font-semibold`}>
            Crear mi rutina
          </AppLink>
          <Link to="#demo" className="inline-flex min-h-11 items-center gap-1 text-[17px] font-medium text-primary transition-opacity hover:opacity-80">
            Ver la app <span aria-hidden="true">›</span>
          </Link>
        </div>
        <p className="mt-4 text-[14px] text-muted-foreground">Plan Free disponible · Sin tarjeta</p>
      </div>

      <div onPointerMove={tiltPhone} onPointerLeave={resetTilt} className="landing-hero-visual relative mx-auto mt-10 flex max-w-[1200px] justify-center px-6 pb-16 sm:mt-14 sm:pb-20 lg:m-0 lg:px-0 lg:py-10">
        <div className="landing-hero-phone relative z-10 w-[min(86%,21rem)] lg:w-[min(21rem,calc((100svh-9rem)*0.48))]" style={{ transform: "perspective(1400px) rotateY(var(--phone-rotate-y, 0deg)) rotateX(var(--phone-rotate-x, 0deg))", transformStyle: "preserve-3d" }}>
          <PhoneFrame screenClassName="h-[44rem] lg:h-[min(44rem,calc(100svh-11rem))]">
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
    <section id="precios" ref={innerRef} aria-labelledby="precios-t" className="scroll-mt-20 px-6 py-24 sm:px-10 sm:py-36">
      <div className="mx-auto max-w-6xl">

        {/* Cabecera — asimétrica, sin centrar */}
        <div className="mb-14 text-center">
          <h2 id="precios-t" className="apple-title">
            Free para registrar.
            <br />
            <span className="text-foreground/55">Plus para progresar.</span>
          </h2>
          <p className="mx-auto mt-5 max-w-md apple-lede">Dos planes. Sin extras ni precios ambiguos.</p>
        </div>

        <div className="mx-auto grid max-w-3xl gap-4 sm:grid-cols-2">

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
                {free.notIncluded.slice(0, 2).map((f) => (
                  <li key={f} className="flex gap-3 type-footnote text-muted-foreground/60">
                    <X className="mt-0.5 h-4 w-4 shrink-0" aria-hidden="true" />{f}
                  </li>
                ))}
              </ul>
              <button type="button" onClick={() => onSelect("free")} className={`${pillLine} mt-8 h-12 w-full rounded-full type-headline`}>
                Crear cuenta
              </button>
            </div>
          )}

          {plus && (
            <div className="relative flex flex-1 flex-col overflow-hidden rounded-sheet bg-card p-7 ring-1 ring-primary/30 sm:p-8">
              <span aria-hidden="true" className="pointer-events-none absolute -right-20 -top-24 h-64 w-64 rounded-full bg-[radial-gradient(closest-side,hsl(var(--primary)/0.18),transparent)]" />
              <p className="type-kicker text-primary">{plus.name}</p>
              <div className="mt-4 flex items-baseline gap-2">
                <span className="type-figure text-[58px] text-foreground">{price(plus.price)}</span>
                <span className="type-title2 text-muted-foreground">€</span>
              </div>
              <p className="mt-1 type-footnote text-muted-foreground">
                al mes{plus.trial_days > 0 ? ` · ${plus.trial_days} días de prueba` : ""}
              </p>
              <p className="mt-0.5 type-footnote text-muted-foreground/80">
                {[perDayAnchor(plus.price), "sin permanencia"].filter(Boolean).join(" · ")}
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
    <section id="historia" aria-labelledby="historia-t" className="scroll-mt-20">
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
        <div className="mt-14 grid gap-10 pt-10 sm:grid-cols-[180px_1fr_1fr] sm:items-start sm:gap-12">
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
    <section aria-labelledby="final-t" className="bg-background px-4 pb-24 sm:px-8 sm:pb-36">
      {/* Cierre como en apple.com: la foto a sangre en una gran tarjeta y todo centrado encima. */}
      <div ref={innerRef} className="relative isolate mx-auto flex min-h-[min(80svh,46rem)] max-w-6xl flex-col items-center justify-end overflow-hidden rounded-[28px] bg-card px-6 pb-14 pt-24 text-center sm:pb-20">
        <img src={finalCoverImg} alt="" aria-hidden="true" loading="lazy" decoding="async" className="absolute inset-0 -z-10 h-full w-full object-cover object-center opacity-70" />
        <span aria-hidden="true" className="absolute inset-0 -z-10 bg-[linear-gradient(to_top,rgb(0_0_0/0.95)_0%,rgb(0_0_0/0.7)_40%,rgb(0_0_0/0.1)_80%)]" />
        <BrandMark size={40} className="text-primary" label="Autopilot" />
        <h2 id="final-t" className="mt-6 max-w-[14ch] apple-title text-white">
          Tu próxima sesión empieza aquí.
        </h2>
        <p className="mx-auto mt-5 max-w-xl apple-lede text-white/75">
          Junta gimnasio y calistenia en tu plan. Registra la sesión y vuelve a ver lo que hiciste.
        </p>
        <div className="mt-9 flex flex-wrap items-center justify-center gap-4">
          <AppLink to="/onboarding" onClick={cta("final")} className={`${pillGold} h-12 rounded-full px-8 text-[17px] font-semibold`}>
            Crear mi rutina gratis
          </AppLink>
          <AppStoreBadges size="compact" align="center" />
        </div>
        <p className="mt-4 text-[14px] text-white/60">Gratis para empezar · Sin tarjeta</p>
      </div>
    </section>
  );
}
