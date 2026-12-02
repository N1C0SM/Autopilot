import { useState } from "react";
import { cn } from "@/shared/lib/utils";

type Mode = "hybrid" | "gym" | "cali";
type Day = { day: string; title: string; items?: [string, string, "Calistenia" | "Gimnasio"][] };
const MODES: { key: Mode; label: string }[] = [
  { key: "hybrid", label: "Híbrido" },
  { key: "gym", label: "Solo gimnasio" },
  { key: "cali", label: "Calistenia lastrada" },
];
const rest = (day: string): Day => ({ day, title: "Descanso" });
const WEEKS: Record<Mode, Day[]> = {
  hybrid: [
    { day: "Lunes", title: "Torso fuerza", items: [["Dominadas lastradas", "4 × 6", "Calistenia"], ["Press banca", "4 × 8", "Gimnasio"], ["Fondos en paralelas", "3 × 10", "Calistenia"]] },
    rest("Martes"),
    { day: "Miércoles", title: "Pierna + core", items: [["Sentadilla con barra", "4 × 8", "Gimnasio"], ["Peso muerto rumano", "3 × 10", "Gimnasio"], ["Crunch abdominal", "3 × 15", "Calistenia"]] },
  ],
  gym: [
    { day: "Lunes", title: "Empuje", items: [["Press banca", "4 × 8", "Gimnasio"], ["Press militar", "3 × 8", "Gimnasio"], ["Extensión de tríceps", "3 × 12", "Gimnasio"]] },
    rest("Martes"),
    { day: "Miércoles", title: "Tirón + pierna", items: [["Remo con barra", "4 × 8", "Gimnasio"], ["Sentadilla con barra", "4 × 8", "Gimnasio"], ["Peso muerto rumano", "3 × 10", "Gimnasio"]] },
  ],
  cali: [
    { day: "Lunes", title: "Tirón lastrado", items: [["Dominadas lastradas", "5 × 5", "Calistenia"], ["Remo en anillas", "3 × 10", "Calistenia"], ["Elevaciones de piernas", "3 × 12", "Calistenia"]] },
    rest("Martes"),
    { day: "Miércoles", title: "Empuje lastrado", items: [["Fondos lastrados", "5 × 5", "Calistenia"], ["Flexiones en anillas", "3 × 12", "Calistenia"], ["Pino asistido", "3 × 30 s", "Calistenia"]] },
  ],
};

/** «Un plan estructurado»: conmutador de modalidad con días de ejemplo. Sin datos de clientes. */
export default function LandingWeekPlan() {
  const [mode, setMode] = useState<Mode>("hybrid");
  return (
    <section aria-labelledby="semana-t" className="border-t border-border/40 px-5 py-16 sm:px-8 sm:py-24">
      <div className="mx-auto max-w-6xl">
        <h2 id="semana-t" className="max-w-3xl text-[clamp(34px,5vw,54px)] font-bold leading-[1.03] tracking-[-0.04em]">Un plan estructurado, no una lista aleatoria.</h2>
        <div role="tablist" aria-label="Tipo de rutina" className="mt-8 inline-flex flex-wrap gap-1 rounded-full bg-card p-1 shadow-[inset_0_1px_0_rgba(255,255,255,0.06)]">
          {MODES.map(({ key, label }) => (
            <button key={key} type="button" role="tab" aria-selected={mode === key} aria-controls="semana-panel" onClick={() => setMode(key)}
              className={cn("h-10 rounded-full px-4 type-subhead font-semibold transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-primary/50",
                mode === key ? "bg-primary text-primary-foreground" : "text-muted-foreground hover:text-foreground")}>{label}</button>
          ))}
        </div>
        <div id="semana-panel" role="tabpanel" key={mode} className="mt-10 grid gap-4 md:grid-cols-3 animate-in fade-in duration-300">
          {WEEKS[mode].map((d) => (
            <article key={d.day} aria-label={`${d.day}: ${d.title}`} className={cn("rounded-[28px] p-5", d.items ? "bg-card shadow-[inset_0_1px_0_rgba(255,255,255,0.06),0_12px_32px_-12px_rgba(0,0,0,0.5)]" : "bg-primary/8 ring-1 ring-primary/25")}>
              <p className="type-footnote font-semibold uppercase tracking-[0.12em] text-muted-foreground">{d.day}</p>
              <h3 className={cn("mt-1 type-headline", !d.items && "text-primary")}>{d.title}</h3>
              {d.items ? (
                <ul className="mt-4">
                  {d.items.map(([name, sets, modality], i) => (
                    <li key={name} className={cn("flex items-center justify-between gap-3 py-3", i > 0 && "sep-t")}>
                      <span className="min-w-0">
                        <span className="block truncate type-subhead font-semibold">{name}</span>
                        <span className={cn("mt-1 inline-block rounded-full px-2 py-0.5 type-caption1 font-semibold", modality === "Calistenia" ? "bg-primary/10 text-primary" : "bg-secondary text-muted-foreground")}>{modality}</span>
                      </span>
                      <span className="shrink-0 type-subhead tabular-nums text-foreground/60">{sets}</span>
                    </li>
                  ))}
                </ul>
              ) : <p className="mt-4 type-footnote text-foreground/60">Recuperación activa. El plan reparte la carga para que llegues fresco.</p>}
            </article>
          ))}
        </div>
        <p className="mt-4 type-footnote text-muted-foreground">Rutinas de ejemplo</p>
      </div>
    </section>
  );
}
