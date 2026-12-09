import { useState } from "react";
import { Apple, Dumbbell, Home, TrendingUp, type LucideIcon } from "lucide-react";
import { cn } from "@/shared/lib/utils";
import { usePlanAvailability } from "@/shared/lib/planCatalog";
import { PhoneAppBar, PhoneFrame, PhoneHome } from "@/web/components/PublicPhone";
import { PublicBasicNutrition, PublicLiveWorkoutScreen, PublicProgressScreen } from "@/web/components/PublicAppScreen";

type TabKey = "home" | "training" | "nutrition" | "progress";
const TABS: { key: TabKey; label: string; icon: LucideIcon; text: string }[] = [
  { key: "home", label: "Hoy", icon: Home, text: "Tu próxima sesión, la semana y las cifras del día, nada más abrir." },
  { key: "training", label: "Entrenar", icon: Dumbbell, text: "Series, kilos y descanso con aro. Registras en segundos." },
  { key: "nutrition", label: "Nutrición", icon: Apple, text: "Calorías y macros calculados para tu objetivo." },
  { key: "progress", label: "Progreso", icon: TrendingUp, text: "Tu fuerza en una gráfica real, ejercicio a ejercicio." },
];

/** «Una app. Cuatro pilares»: pestañas que cambian la pantalla del iPhone. Solo datos de ejemplo. */
export default function LandingAppTabs() {
  const plans = usePlanAvailability();
  const [active, setActive] = useState<TabKey>("home");
  const current = TABS.find((t) => t.key === active)!;
  return (
    <section id="demo" aria-labelledby="pilares-t" className="scroll-mt-20 border-t border-border/40 px-5 py-16 sm:px-8 sm:py-24">
      <div className="mx-auto grid max-w-6xl items-center gap-12 lg:grid-cols-[minmax(0,1fr)_380px] lg:gap-20">
        <div className="max-w-xl">
          <h2 id="pilares-t" className="text-[clamp(34px,5vw,54px)] font-bold leading-[1.03] tracking-[-0.04em]">Una app. Cuatro pilares.</h2>
          <div role="tablist" aria-label="Pantallas de la app" className="mt-8 inline-flex flex-wrap gap-1 rounded-full bg-card p-1 shadow-[inset_0_1px_0_rgba(255,255,255,0.06)]">
            {TABS.map(({ key, label, icon: Icon }) => (
              <button key={key} type="button" role="tab" aria-selected={active === key} aria-controls="pilares-panel" onClick={() => setActive(key)}
                className={cn("flex h-10 items-center gap-2 rounded-full px-4 type-subhead font-semibold transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-primary/50",
                  active === key ? "bg-primary text-primary-foreground" : "text-muted-foreground hover:text-foreground")}>
                <Icon aria-hidden="true" className="h-4 w-4" />{label}
              </button>
            ))}
          </div>
          <p key={active} className="mt-6 max-w-md type-body text-foreground/70 animate-in fade-in duration-300">{current.text}</p>
          <p className="mt-3 type-footnote text-muted-foreground">Datos de ejemplo</p>
        </div>
        <div id="pilares-panel" role="tabpanel" aria-label={current.label} className="mx-auto w-full max-w-[340px]">
          <PhoneFrame screenClassName="h-[40rem]">
            <PhoneAppBar avatar="A" quickMenu={active === "home"} />
            <div key={active} className="min-h-0 flex-1 overflow-hidden px-4 pt-2 animate-in fade-in duration-300">
              {active === "home" && <PhoneHome plans={plans} name="Álex" />}
              {active === "training" && <PublicLiveWorkoutScreen />}
              {active === "nutrition" && <PublicBasicNutrition plus={plans.plus} plusName={plans.plusName} />}
              {active === "progress" && <PublicProgressScreen />}
            </div>
          </PhoneFrame>
        </div>
      </div>
    </section>
  );
}
