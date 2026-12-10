import { PhoneAppBar, PhoneFrame, PhoneHome, PhoneTabBar } from "@/web/components/PublicPhone";
import { PublicBasicNutrition, PublicExerciseLibraryScreen, PublicProgressScreen, PublicTrainingScreen } from "@/web/components/PublicAppScreen";
import { usePlanAvailability } from "@/shared/lib/planCatalog";
import { TABS } from "@/app/components/mobile/MobileTabBar";
import { useState } from "react";

const descriptions: Record<string, { eyebrow: string; title: string; text: string }> = {
  home: { eyebrow: "Hoy", title: "Qué toca y cómo va la semana.", text: "Ve la sesión del día y las cifras de tus entrenos de esta semana." },
  library: { eyebrow: "Ejercicios", title: "Consulta cada movimiento.", text: "La biblioteca reúne nombres y fotos para que encuentres el ejercicio que buscas." },
  nutrition: { eyebrow: "Nutrición", title: "Tus cifras de alimentación, en contexto.", text: "Revisa calorías y macros del día." },
  progress: { eyebrow: "Progreso", title: "Compara tus marcas por ejercicio.", text: "Consulta el historial y la evolución de tus cargas." },
  workout: { eyebrow: "Durante el entreno", title: "Registra peso y repeticiones.", text: "Cada ejercicio muestra tus series y el registro anterior." },
};

/** Demo de la app iOS: el usuario elige una pestaña; la página continúa con scroll normal. */
export default function PhoneStory() {
  const plans = usePlanAvailability();
  const [active, setActive] = useState("home");
  const copy = active === "nutrition" && plans.plus
    ? { ...descriptions.nutrition, text: `Revisa calorías y macros. ${plans.plusName} también incluye el plan de nutrición y las comidas.` }
    : descriptions[active];
  return <section id="demo" aria-labelledby="story-title" className="scroll-mt-20 px-5 py-24 sm:px-8 sm:py-36">
    <div className="mx-auto grid max-w-6xl items-center gap-10 md:grid-cols-[minmax(0,1fr)_minmax(20rem,0.82fr)] md:gap-16">
      <div className="max-w-xl">
        <p className="type-kicker text-muted-foreground">Mira la app por dentro</p>
        <h2 id="story-title" className="mt-3 apple-title">Una sola rutina para anillas, barra y pesas.</h2>
        <p className="mt-5 max-w-md apple-lede">Prueba Hoy, Ejercicios, Nutrición y Progreso. Pulsa «Empezar» para ver un entreno.</p>
        <div aria-live="polite" className="mt-8 border-l-2 border-primary pl-5">
          <p className="type-kicker text-primary">{copy.eyebrow}</p>
          <h3 className="mt-2 type-title2">{copy.title}</h3>
          <p className="mt-3 max-w-md type-body text-muted-foreground">{copy.text}</p>
        </div>
        <p className="mt-5 type-footnote text-muted-foreground">La vista del teléfono usa datos de ejemplo.</p>
      </div>
      <div className="relative mx-auto w-full max-w-[22rem] [perspective:1200px] lg:max-w-[min(22rem,calc((100svh-7rem)*0.48))]">
        <div className="landing-demo-phone">
          <PhoneFrame screenClassName="h-[44rem] lg:h-[min(44rem,calc(100svh-9rem))]">
            <PhoneAppBar avatar="A" quickMenu={active === "home"} />
            <div key={active} className="min-h-0 flex-1 overflow-y-auto px-4 pb-24 pt-3">
              {active === "home" && <PhoneHome plans={plans} name="Álex" onSession={() => setActive("workout")} />}
              {active === "workout" && <><button type="button" onClick={() => setActive("home")} className="mb-3 min-h-11 type-subhead text-primary"><span aria-hidden="true">← </span>Volver a Hoy</button><PublicTrainingScreen active /></>}
              {active === "library" && <PublicExerciseLibraryScreen />}
              {active === "nutrition" && <PublicBasicNutrition plus={plans.plus} plusName={plans.plusName} />}
              {active === "progress" && <PublicProgressScreen />}
            </div>
            {active !== "workout" && <PhoneTabBar tabs={TABS} active={active} onSelect={setActive} />}
          </PhoneFrame>
        </div>
      </div>
    </div>
  </section>;
}
