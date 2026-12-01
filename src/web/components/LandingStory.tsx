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
      <div className="min-h-0 flex-1 overflow-y-auto px-4 pb-24 pt-3">{children}</div>
      {active !== "training" && <PhoneTabBar tabs={tabs} active={active} onSelect={() => undefined} disabled />}
    </PhoneFrame>
  );
}

const features = [
  {
    number: "01",
    label: "PLAN DE ENTRENAMIENTO",
    title: "Llegas sabiendo qué toca.",
    description: "Tu semana y la siguiente sesión, claras desde que abres la app. Sin empezar de cero cada vez.",
    active: "home",
    screen: <TodayPreview />,
  },
  {
    number: "02",
    label: "SERIE A SERIE",
    title: "Registra el esfuerzo mientras sucede.",
    description: "Peso, repeticiones y descansos en el mismo sitio. Tu historial queda listo para la próxima sesión.",
    active: "training",
    screen: <PublicTrainingScreen active done={2} />,
  },
  {
    number: "03",
    label: "PROGRESO",
    title: "Mira lo que tu constancia construye.",
    description: "Tus marcas y la evolución de tu fuerza, conectadas a las sesiones que registras.",
    active: "progress",
    screen: <PublicProgressScreen />,
  },
] as const;

export default function LandingStory() {
  return (
    <section id="metodo" aria-labelledby="story-title" className="scroll-mt-20 px-5 py-20 sm:px-8 sm:py-28">
      <div className="mx-auto max-w-6xl">
        <header className="mb-12 max-w-3xl sm:mb-16">
          <p className="text-[13px] font-semibold uppercase tracking-[0.16em] text-primary">Del plan a la última repetición</p>
          <h2 id="story-title" className="mt-4 text-[38px] font-bold leading-[1.02] tracking-[-0.045em] sm:text-[58px]">
            Todo tu entrenamiento.<br /><span className="text-muted-foreground">En la misma dirección.</span>
          </h2>
          <p className="mt-5 max-w-2xl text-[16px] leading-7 text-muted-foreground sm:text-[18px]">
            Así se ve Autopilot cuando la planificación, el registro y tu progreso trabajan juntos.
          </p>
        </header>

        <div>
          {features.map((feature, index) => {
            const reverse = index === 1;
            return (
              <article key={feature.number} className="grid items-center gap-8 border-t border-border/70 py-12 sm:py-16 lg:min-h-[610px] lg:grid-cols-2 lg:gap-12 lg:py-12">
                <div className={reverse ? "lg:order-2" : ""}>
                  <div className="flex items-center gap-4">
                    <span className="type-figure text-[58px] leading-none text-primary sm:text-[76px]">{feature.number}</span>
                    <span className="text-[11px] font-semibold tracking-[0.15em] text-muted-foreground sm:text-[12px]">{feature.label}</span>
                  </div>
                  <h3 className="mt-6 max-w-xl text-[36px] font-bold leading-[1.04] tracking-[-0.04em] sm:text-[48px] lg:text-[54px]">{feature.title}</h3>
                  <p className="mt-5 max-w-lg text-[16px] leading-7 text-muted-foreground sm:text-[18px]">{feature.description}</p>
                </div>

                <div className={`mx-auto w-full ${reverse ? "lg:order-1" : ""}`}>
                  <div role="img" aria-label={`Vista de ejemplo de ${feature.label.toLowerCase()}, con datos ficticios`} className="relative h-[540px] w-full overflow-hidden">
                    <div aria-hidden="true" className="absolute inset-x-5 bottom-3 top-8 rounded-[28px] bg-card/70 sm:inset-x-10" />
                    <span aria-hidden="true" className="type-figure absolute right-8 top-6 text-[120px] leading-none text-primary/10 sm:right-14 sm:text-[160px]">{feature.number}</span>
                    <div aria-hidden="true" className="absolute left-1/2 top-1/2 h-64 w-64 -translate-x-1/2 -translate-y-1/2 rounded-full bg-primary/10 blur-3xl" />
                    <div aria-hidden="true" className="absolute left-1/2 top-0 w-[352px] -translate-x-1/2 origin-top scale-75">
                      <FeaturePhone active={feature.active}>{feature.screen}</FeaturePhone>
                    </div>
                  </div>
                  <p className="mt-2 text-center text-[11px] text-muted-foreground">Vista de ejemplo · datos ficticios</p>
                </div>
              </article>
            );
          })}
        </div>
      </div>
    </section>
  );
}
