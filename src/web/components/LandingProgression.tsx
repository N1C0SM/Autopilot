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
        <h2 id="motor-t" className="max-w-3xl text-[clamp(34px,5vw,54px)] font-bold leading-[1.03] tracking-[-0.04em]">Aprende de lo que registras.</h2>
        <ol className="mt-12 grid gap-4 md:grid-cols-3">
          {STEPS.map((s, i) => (
            <li key={s.n} className="flex flex-col rounded-[28px] bg-card p-7 shadow-[inset_0_1px_0_rgba(255,255,255,0.06),0_12px_32px_-12px_rgba(0,0,0,0.5)]">
              <span className="type-footnote font-bold tabular-nums text-primary">{s.n}</span>
              <h3 className="mt-3 type-title3">{s.title}</h3>
              <p className="mt-2 flex-1 type-subhead text-foreground/65">{s.text}</p>
              <p className={`mt-8 font-figure text-[32px] font-bold leading-none tracking-[-0.02em] tabular-nums ${i === 2 ? "text-primary" : "text-foreground/80"}`}>{s.figure}</p>
            </li>
          ))}
        </ol>
        <p className="mt-4 type-footnote text-muted-foreground">Cifras de ejemplo{a.plus ? ` · La progresión automática está en ${a.plusName}.` : ""}</p>
      </div>
    </section>
  );
}
