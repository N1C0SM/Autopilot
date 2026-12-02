import { Check, Dumbbell } from "lucide-react";
import { MuscleMap } from "@/app/components/MuscleMap";
import { usePlanAvailability } from "@/shared/lib/planCatalog";
import { PublicRestProgressionScreen } from "@/web/components/PublicAppScreen";

const hybridExercises = [
  { name: "Dominadas lastradas", modality: "Calistenia", detail: "+20 kg · 4 × 6" },
  { name: "Fondos en anillas", modality: "Calistenia", detail: "Peso corporal · 3 × 10" },
  { name: "Sentadilla con barra", modality: "Gimnasio", detail: "80 kg · 4 × 8" },
];

const biomechanicsExamples = [
  {
    id: "dominadas-lastradas",
    exercise: "Dominadas lastradas",
    target: "Dorsales",
    primary: ["Espalda"],
    synergists: ["Bíceps", "Romboides"],
    lines: [
      "Desde suspensión activa, lleva los codos hacia las costillas sin balancear el tronco.",
      "Los dorsales extienden el hombro; bíceps y romboides asisten.",
    ],
  },
  {
    id: "press-militar",
    exercise: "Press militar",
    target: "Deltoides",
    primary: ["Hombros"],
    synergists: ["Tríceps", "Trapecios"],
    lines: [
      "Empuja la barra sobre la cabeza con las costillas controladas y las muñecas apiladas.",
      "El deltoides eleva el brazo; el tríceps completa la extensión del codo.",
    ],
  },
] as const;

const comparisonRows = [
  {
    category: "Carga y progresión",
    hevy: "Libreta en blanco que tienes que rellenar tú",
    autopilot: "Calcula qué peso levantar hoy para no estancarte",
    plus: true,
  },
  {
    category: "Disciplinas",
    hevy: "Diseñado solo para pesas y máquinas tradicionales",
    autopilot: "Híbrido real: básicos con lastre, anillas y barra en la misma rutina",
  },
  {
    category: "Nutrición",
    hevy: "Cero (tienes que usar otra app aparte)",
    autopilot: "Calorías y macros integrados y ajustados a tu gasto",
    plus: true,
  },
  {
    category: "Enfoque",
    hevy: "Feed social y distracciones",
    autopilot: "Sin ruido: entras, registras y progresas",
  },
] as const;

export default function LandingFeatures() {
  const availability = usePlanAvailability();
  const plusPlan = availability.plus
    ? availability.plans.find((plan) => plan.key === "training")
    : undefined;

  return (
    <section id="funciones" aria-label="Funciones del tracker" className="scroll-mt-20">
      <article aria-labelledby="live-training-title" className="border-t border-border/40 px-5 py-16 sm:px-8 sm:py-24">
        <div className="mx-auto grid max-w-6xl items-center gap-12 lg:grid-cols-[minmax(0,0.9fr)_minmax(0,1.1fr)] lg:gap-20">
          <div className="max-w-xl">
            <h2 id="live-training-title" className="text-[clamp(34px,5vw,54px)] font-bold leading-[1.03] tracking-[-0.04em]">
              Cada serie, con sus datos.
            </h2>
            <p className="mt-5 max-w-lg type-body text-foreground/70">
              Consulta RPE o RIR mientras descansas. Al terminar, Autopilot convierte tus registros en una propuesta para la próxima sesión.
            </p>
          </div>
          <PublicRestProgressionScreen />
        </div>
      </article>

      <article aria-labelledby="hybrid-title" className="border-t border-border/40 bg-card/20 px-5 py-16 sm:px-8 sm:py-24">
        <div className="mx-auto grid max-w-6xl items-center gap-12 lg:grid-cols-[390px_1fr] lg:gap-20">
          <div role="group" aria-label="Ejemplo de rutina híbrida" className="order-2 overflow-hidden rounded-[28px] bg-card p-5 shadow-[inset_0_1px_0_rgba(255,255,255,0.06),0_20px_40px_-16px_rgba(0,0,0,0.6)] sm:p-6 lg:order-1">
            <div className="flex items-center justify-between border-b border-border/60 pb-4">
              <div>
                <p className="type-footnote text-muted-foreground">Rutina · Torso y pierna</p>
                <p className="mt-1 type-headline">Sesión de hoy</p>
              </div>
              <Dumbbell aria-hidden="true" className="h-5 w-5 text-primary" />
            </div>
            <ol className="divide-y divide-border/50">
              {hybridExercises.map((exercise, index) => (
                <li key={exercise.name} className="flex items-center gap-3 py-4">
                  <span className="flex h-9 w-9 shrink-0 items-center justify-center rounded-full bg-secondary type-footnote font-semibold tabular-nums text-muted-foreground">{index + 1}</span>
                  <span className="min-w-0 flex-1">
                    <span className="flex flex-wrap items-center gap-2">
                      <span className="type-subhead font-semibold">{exercise.name}</span>
                      <span className={`rounded-full px-2 py-0.5 type-caption1 font-semibold ${exercise.modality === "Calistenia" ? "bg-primary/10 text-primary" : "bg-secondary text-muted-foreground"}`}>
                        {exercise.modality}
                      </span>
                    </span>
                    <span className="mt-0.5 block type-footnote tabular-nums text-muted-foreground">{exercise.detail}</span>
                  </span>
                  <Check aria-label="Incluido en la rutina" className="h-4 w-4 shrink-0 text-primary" />
                </li>
              ))}
            </ol>
          </div>
          <div className="order-1 max-w-xl lg:order-2">
            <h2 id="hybrid-title" className="text-[clamp(34px,5vw,54px)] font-bold leading-[1.03] tracking-[-0.04em]">
              Una rutina. Barra, anillas y lastre.
            </h2>
            <p className="mt-5 max-w-lg type-body text-foreground/70">
              Combina dominadas lastradas, fondos en anillas y sentadilla con barra en la misma planificación. Sin separar tu entrenamiento por disciplina.
            </p>
          </div>
        </div>
      </article>

      <article aria-labelledby="biomechanics-title" className="border-t border-border/40 px-5 py-16 sm:px-8 sm:py-24">
        <div className="mx-auto max-w-6xl">
          <div className="max-w-3xl">
            <h2 id="biomechanics-title" className="text-[clamp(34px,5vw,54px)] font-bold leading-[1.03] tracking-[-0.04em]">
              Biomecánica sin dudas
            </h2>
            <p className="mt-5 max-w-2xl type-body text-foreground/70">
              Cada ficha identifica la musculatura principal y resume la mecánica del movimiento.
            </p>
          </div>
          <div className="mt-10 grid gap-4 sm:grid-cols-2">
            {biomechanicsExamples.map((example) => (
              <article key={example.id} aria-labelledby={`${example.id}-title`} className="flex items-center gap-4 rounded-[28px] bg-card p-4 shadow-[inset_0_1px_0_rgba(255,255,255,0.06),0_12px_32px_-12px_rgba(0,0,0,0.5)] sm:gap-5 sm:p-5">
                <div className="flex h-[132px] w-[92px] shrink-0 items-center justify-center rounded-[22px] bg-background">
                  <MuscleMap primary={[...example.primary]} synergists={[...example.synergists]} size={68} />
                </div>
                <div className="min-w-0">
                  <p className="type-footnote font-semibold uppercase tracking-[0.12em] text-primary">Músculo diana · {example.target}</p>
                  <h3 id={`${example.id}-title`} className="mt-1.5 type-headline">{example.exercise}</h3>
                  <div className="mt-3 space-y-1.5 type-footnote leading-relaxed text-foreground/65">
                    {example.lines.map((line) => <p key={line}>{line}</p>)}
                  </div>
                </div>
              </article>
            ))}
          </div>
        </div>
      </article>

      <article aria-labelledby="comparison-title" className="border-y border-border/40 px-5 py-16 sm:px-8 sm:py-24">
        <div className="mx-auto max-w-6xl">
          <h2 id="comparison-title" className="max-w-3xl text-[clamp(34px,5vw,54px)] font-bold leading-[1.03] tracking-[-0.04em]">
            No solo registres. Decide la carga.
          </h2>
          <div role="region" aria-label="Comparativa desplazable entre Hevy y Autopilot" tabIndex={0} className="mt-10 overflow-x-auto overscroll-x-contain rounded-[28px] bg-card shadow-[inset_0_1px_0_rgba(255,255,255,0.06)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-primary/50">
            <table aria-label="Comparativa entre Hevy y Autopilot" className="min-w-[640px] w-full table-fixed text-left">
              <thead className="bg-secondary/30">
                <tr>
                  <th scope="col" className="w-[28%] px-2.5 py-3 type-footnote font-semibold text-muted-foreground sm:px-5">Área</th>
                  <th scope="col" className="w-[36%] px-2.5 py-3 type-footnote font-semibold text-muted-foreground sm:px-5">Hevy</th>
                  <th scope="col" className="w-[36%] px-2.5 py-3 type-footnote font-semibold text-primary sm:px-5">Autopilot</th>
                </tr>
              </thead>
              <tbody>
                {comparisonRows.map((row) => (
                  <tr key={row.category} className="border-t border-border/50 align-top">
                    <th scope="row" className="px-2.5 py-4 type-footnote font-semibold sm:px-5 sm:type-subhead">{row.category}</th>
                    <td className="px-2.5 py-4 type-footnote leading-relaxed text-foreground/50 sm:px-5 sm:type-subhead">{row.hevy}</td>
                    <td className="px-2.5 py-4 type-footnote leading-relaxed text-foreground/85 sm:px-5 sm:type-subhead">
                      {row.autopilot}
                      {"plus" in row && row.plus && plusPlan && (
                        <span className="mt-2 block w-fit rounded-full bg-primary/10 px-2.5 py-1 type-caption1 font-semibold text-primary">{plusPlan.name}</span>
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
          {plusPlan && <p className="mt-4 type-footnote text-muted-foreground">La progresión de cargas y la nutrición están disponibles en {plusPlan.name}.</p>}
        </div>
      </article>
    </section>
  );
}
