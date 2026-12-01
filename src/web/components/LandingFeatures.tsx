import { Check, Dumbbell } from "lucide-react";
import { PhoneAppBar, PhoneFrame } from "@/web/components/PublicPhone";
import { PublicLiveWorkoutScreen } from "@/web/components/PublicAppScreen";

const hybridExercises = [
  { name: "Dominadas lastradas", detail: "+20 kg · 4 × 6" },
  { name: "Fondos en anillas", detail: "Peso corporal · 3 × 10" },
  { name: "Sentadilla con barra", detail: "80 kg · 4 × 8" },
];

export default function LandingFeatures() {
  return (
    <section id="funciones" aria-label="Funciones del tracker" className="scroll-mt-20">
      <article aria-labelledby="live-training-title" className="border-t border-border/50 px-5 py-20 sm:px-8 sm:py-28">
        <div className="mx-auto grid max-w-6xl items-center gap-12 lg:grid-cols-[1fr_390px] lg:gap-20">
          <div className="max-w-xl">
            <p className="type-footnote font-semibold uppercase tracking-[0.16em] text-primary">Registro en vivo</p>
            <h2 id="live-training-title" className="mt-4 text-[clamp(34px,5vw,54px)] font-bold leading-[1.03] tracking-[-0.04em]">
              Cada serie, con sus datos.
            </h2>
            <p className="mt-5 max-w-lg type-body text-foreground/75">
              Registra kilos y repeticiones mientras entrenas. Consulta RPE o RIR y controla el descanso desde la misma pantalla.
            </p>
          </div>
          <div className="mx-auto w-full max-w-[340px]">
            <PhoneFrame screenClassName="h-[43rem]">
              <PhoneAppBar avatar="A" />
              <div className="min-h-0 flex-1 overflow-hidden"><PublicLiveWorkoutScreen /></div>
            </PhoneFrame>
          </div>
        </div>
      </article>

      <article aria-labelledby="hybrid-title" className="border-t border-border/50 bg-card/30 px-5 py-20 sm:px-8 sm:py-28">
        <div className="mx-auto grid max-w-6xl items-center gap-12 lg:grid-cols-[390px_1fr] lg:gap-20">
          <div aria-label="Ejemplo de rutina híbrida" className="order-2 overflow-hidden rounded-[24px] border border-border bg-background p-4 sm:p-6 lg:order-1">
            <div className="flex items-center justify-between border-b border-border pb-4">
              <div>
                <p className="type-footnote text-muted-foreground">Rutina · Torso y pierna</p>
                <p className="mt-1 type-headline">Sesión de hoy</p>
              </div>
              <Dumbbell aria-hidden="true" className="h-5 w-5 text-primary" />
            </div>
            <ol className="divide-y divide-border">
              {hybridExercises.map((exercise, index) => (
                <li key={exercise.name} className="flex items-center gap-3 py-4">
                  <span className="flex h-9 w-9 shrink-0 items-center justify-center rounded-full bg-card type-footnote font-semibold tabular-nums text-muted-foreground">{index + 1}</span>
                  <span className="min-w-0 flex-1">
                    <span className="block type-subhead font-semibold">{exercise.name}</span>
                    <span className="mt-0.5 block type-footnote tabular-nums text-muted-foreground">{exercise.detail}</span>
                  </span>
                  <Check aria-label="Incluido en la rutina" className="h-4 w-4 shrink-0 text-primary" />
                </li>
              ))}
            </ol>
          </div>
          <div className="order-1 max-w-xl lg:order-2">
            <p className="type-footnote font-semibold uppercase tracking-[0.16em] text-primary">La matriz híbrida</p>
            <h2 id="hybrid-title" className="mt-4 text-[clamp(34px,5vw,54px)] font-bold leading-[1.03] tracking-[-0.04em]">
              Una rutina. Barra, anillas y lastre.
            </h2>
            <p className="mt-5 max-w-lg type-body text-foreground/75">
              Combina dominadas lastradas, fondos en anillas y sentadilla con barra en la misma planificación. Sin separar tu entrenamiento por disciplina.
            </p>
          </div>
        </div>
      </article>

      <article aria-labelledby="comparison-title" className="border-y border-border/50 px-5 py-20 sm:px-8 sm:py-28">
        <div className="mx-auto max-w-6xl">
          <p className="type-footnote font-semibold uppercase tracking-[0.16em] text-primary">La verdad frente a Hevy</p>
          <h2 id="comparison-title" className="mt-4 max-w-3xl text-[clamp(34px,5vw,54px)] font-bold leading-[1.03] tracking-[-0.04em]">
            No solo registres. Decide la carga.
          </h2>
          <div className="mt-10 overflow-hidden rounded-[22px] border border-border">
            <div className="grid grid-cols-[minmax(90px,0.55fr)_1fr] bg-card px-4 py-3 type-footnote font-semibold text-muted-foreground sm:px-6">
              <span>App</span><span>Qué haces en tu próxima sesión</span>
            </div>
            <div className="grid grid-cols-[minmax(90px,0.55fr)_1fr] border-t border-border px-4 py-5 sm:px-6">
              <span className="type-subhead font-semibold">Hevy</span>
              <span className="type-subhead text-foreground/75">Te da una libreta vacía.</span>
            </div>
            <div className="grid grid-cols-[minmax(90px,0.55fr)_1fr] border-t border-border bg-primary/[0.04] px-4 py-5 sm:px-6">
              <span className="type-subhead font-semibold text-primary">Autopilot</span>
              <span className="type-subhead text-foreground/85">Te dice qué peso levantar hoy para no estancarte.</span>
            </div>
          </div>
          <p className="mt-4 type-footnote text-muted-foreground">La recomendación de sobrecarga progresiva está disponible en Plus.</p>
        </div>
      </article>
    </section>
  );
}
