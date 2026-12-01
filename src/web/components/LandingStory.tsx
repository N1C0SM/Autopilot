import type { ReactNode } from "react";
import { CalendarDays, Dumbbell, TrendingUp } from "lucide-react";
import { usePlanAvailability } from "@/shared/lib/planCatalog";
import { PhoneAppBar, PhoneFrame, PhoneHome, PhoneTabBar } from "@/web/components/PublicPhone";
import { PublicProgressScreen, PublicTrainingScreen } from "@/web/components/PublicAppScreen";

const tabs = [
  { key: "home", label: "Hoy", icon: CalendarDays },
  { key: "training", label: "Entrenar", icon: Dumbbell },
  { key: "progress", label: "Progreso", icon: TrendingUp },
] as const;

function TodayPreview() {
  const plans = usePlanAvailability();
  return <PhoneHome plans={plans} name="Alex" heading />;
}

function FeaturePhone({ active, children }: { active: string; children: ReactNode }) {
  return (
    <PhoneFrame screenClassName="h-[44rem]">
      <PhoneAppBar avatar="A" />
      <div className="min-h-0 flex-1 overflow-hidden px-4 pb-24 pt-3">{children}</div>
      {active !== "training" && <PhoneTabBar tabs={tabs} active={active} onSelect={() => undefined} disabled />}
    </PhoneFrame>
  );
}

const features = [
  {
    number: "01",
    label: "TU DÍA",
    title: "Siempre sabes cuál es el siguiente paso.",
    description: "Tu semana de entrenamiento, tu sesión de hoy y tus básicos, juntos en una sola pantalla.",
    active: "home",
    screen: <TodayPreview />,
  },
  {
    number: "02",
    label: "EN EL ENTRENAMIENTO",
    title: "Registra cada serie mientras entrenas.",
    description: "Anota peso y repeticiones en el momento. Sin depender de lo que recuerdes al salir del gimnasio.",
    active: "training",
    screen: <PublicTrainingScreen active done={2} />,
  },
  {
    number: "03",
    label: "TU PROGRESO",
    title: "Mira cómo evoluciona tu fuerza.",
    description: "Cada registro alimenta tu historial para que puedas ver el progreso, no solo intuirlo.",
    active: "progress",
    screen: <PublicProgressScreen />,
  },
] as const;

export default function LandingStory() {
  return (
    <section id="metodo" aria-labelledby="story-title" className="scroll-mt-20 px-5 py-16 sm:px-8 sm:py-24">
      <div className="mx-auto max-w-6xl">
        <div className="mb-10 max-w-2xl sm:mb-14">
          <p className="text-[13px] font-semibold uppercase tracking-[0.16em] text-primary">Así se siente entrenar con Autopilot</p>
          <h2 id="story-title" className="mt-4 text-[36px] font-bold leading-[1.04] tracking-[-0.04em] sm:text-[52px]">
            Menos vueltas.<br />Más intención en cada sesión.
          </h2>
          <p className="mt-4 max-w-xl text-[16px] leading-7 text-muted-foreground sm:text-[18px]">
            Un plan claro, un registro fácil y una forma real de ver lo que estás construyendo.
          </p>
        </div>

        <div className="grid gap-4 md:grid-cols-3">
          {features.map((feature) => (
            <article key={feature.number} className="flex min-h-[650px] flex-col overflow-hidden rounded-[28px] bg-card px-5 pt-6 sm:px-6">
              <div className="flex items-center gap-3">
                <span className="type-figure text-[34px] leading-none text-primary">{feature.number}</span>
                <span className="text-[11px] font-semibold tracking-[0.14em] text-muted-foreground">{feature.label}</span>
              </div>
              <h3 className="mt-5 max-w-sm text-[25px] font-bold leading-[1.1] tracking-[-0.025em]">{feature.title}</h3>
              <p className="mt-3 min-h-[66px] text-[14px] leading-6 text-muted-foreground">{feature.description}</p>
              <div aria-hidden="true" className="relative mt-auto flex h-[437px] justify-center overflow-hidden pt-2">
                <div className="absolute left-1/2 top-2 w-[352px] -translate-x-1/2 origin-top scale-[0.62]">
                  <FeaturePhone active={feature.active}>{feature.screen}</FeaturePhone>
                </div>
              </div>
              <p className="pb-5 pt-2 text-center text-[11px] text-muted-foreground">Vista de ejemplo · datos ficticios</p>
            </article>
          ))}
        </div>
      </div>
    </section>
  );
}
