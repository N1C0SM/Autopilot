import { usePlanAvailability } from "@/shared/lib/planCatalog";

const STEPS = [
  { n: "01", title: "Registras", text: "Kilos, repeticiones y esfuerzo (RPE o RIR) de cada serie.", figure: "36 kg × 8 · RPE 8" },
  { n: "02", title: "Autopilot analiza", text: "Compara la sesión con tu objetivo de repeticiones y con tu historial.", figure: "Objetivo cumplido" },
  { n: "03", title: "Próxima sesión", text: "Propone subir carga, repeticiones o mantener según cómo te fue.", figure: "38 kg × 8" },
];

/** Motor de sobrecarga progresiva en tres pasos. Cifras de ejemplo. */
export default function LandingProgression() {
  const a = usePlanAvailability();
  return (
    <section aria-labelledby="motor-t" className="border-t border-border/40 bg-card/15 px-5 py-16 sm:px-8 sm:py-24">
      <div className="mx-auto max-w-6xl">
        <h2 id="motor-t" className="max-w-3xl type-poster text-[clamp(31px,4.6vw,50px)]">Aprende de lo que registras.</h2>
        <ol className="mt-12 grid gap-4 md:grid-cols-3">
          {STEPS.map((s, i) => (
            <li key={s.n} className="flex flex-col border-t border-border pt-5 md:border-l md:border-t-0 md:pl-6 md:pt-0 md:first:border-l-0 md:first:pl-0">
              <span className="font-figure text-[20px] font-extrabold tabular-nums text-primary">{s.n}</span>
              <h3 className="mt-2 type-poster text-[23px]">{s.title}</h3>
              <p className="mt-2 flex-1 type-subhead text-foreground/65">{s.text}</p>
              <p className={`mt-8 type-figure font-bold tabular-nums ${i === 2 ? "text-primary" : "text-foreground/80"}`}>{s.figure}</p>
            </li>
          ))}
        </ol>
        <p className="mt-4 type-footnote text-muted-foreground">Cifras de ejemplo{a.plus ? ` · La progresión automática está en ${a.plusName}.` : ""}</p>
      </div>
    </section>
  );
}
