import { usePlanAvailability } from "@/shared/lib/planCatalog";
import { PhoneHome } from "@/web/components/PublicPhone";
import { PublicProgressScreen } from "@/web/components/PublicAppScreen";
import ExerciseProgressChart from "@/app/components/dashboard/ExerciseProgressChart";
import { previewHistory } from "@/web/components/previewData";

// ─── Cronómetro de descanso — SVG real, nada de imágenes ──────────────────────

function RestTimerSVG() {
  const r = 80;
  const circ = 2 * Math.PI * r;
  const fill = 0.58; // 58% completado
  const dash = circ * fill;
  const gap  = circ - dash;

  return (
    <div className="relative mx-auto w-[220px]">
      <svg viewBox="0 0 220 220" fill="none" aria-hidden="true">
        {/* Track */}
        <circle cx="110" cy="110" r={r} stroke="hsl(var(--border))" strokeWidth="3" />
        {/* Arc dorado */}
        <circle
          cx="110" cy="110" r={r}
          stroke="hsl(var(--primary))"
          strokeWidth="3"
          strokeLinecap="round"
          strokeDasharray={`${dash} ${gap}`}
          transform="rotate(-90 110 110)"
        />
      </svg>
      {/* Centro */}
      <div className="absolute inset-0 flex flex-col items-center justify-center gap-0.5">
        <span className="text-[10px] font-bold uppercase tracking-[0.18em] text-foreground/40">Descanso</span>
        <span className="font-figure text-[52px] font-bold leading-none tracking-[-0.04em] tabular-nums">1:45</span>
        <span className="text-[12px] text-foreground/40">de 2:30</span>
      </div>
    </div>
  );
}

// ─── SECCIÓN PRINCIPAL ────────────────────────────────────────────────────────
// No hay grids iguales. No hay estructura predecible.
// Tres momentos distintos del entreno, tres tratamientos visuales distintos.

export default function LandingStory() {
  const plans = usePlanAvailability();

  return (
    <section id="funciones" aria-label="Autopilot en acción" className="scroll-mt-20">

      {/* ══════════════════════════════════════════════════════════════════════
          MOMENTO 1 — La sesión de hoy
          Texto a la izquierda. UI a la derecha SIN marco de teléfono.
          Sangría extrema en el título para crear tensión tipográfica.
      ══════════════════════════════════════════════════════════════════════ */}
      <div className="border-t border-border/50 px-6 py-24 sm:px-10 sm:py-32">
        <div className="mx-auto max-w-6xl">
          {/* Número editorial — no es un badge, es parte del layout */}
          <p className="font-figure text-[clamp(80px,12vw,160px)] font-bold leading-none tracking-[-0.05em] text-foreground/[0.04] select-none" aria-hidden="true">
            01
          </p>
          <div className="-mt-6 grid items-center gap-16 sm:-mt-10 lg:grid-cols-[1fr_420px]">
            <div>
              <h2 className="text-[clamp(36px,5.5vw,64px)] font-bold leading-[1.04] tracking-[-0.04em]">
                Siempre sabes
                <br />
                qué toca.
              </h2>
              <p className="mt-6 max-w-[440px] text-[17px] leading-[27px] text-foreground/50">
                Tu semana de entrenamiento, la sesión de hoy y tus básicos de
                nutrición. Una pantalla, cero dudas.
              </p>
              {/* Tres datos técnicos — sin iconos, sin bullets decorativos */}
              <dl className="mt-10 grid grid-cols-3 gap-px border border-border/50 rounded-[16px] overflow-hidden">
                {[
                  ["7", "días planificados"],
                  ["∞", "ejercicios"],
                  ["1", "pantalla"],
                ].map(([v, l]) => (
                  <div key={l} className="bg-card px-4 py-5">
                    <dt className="font-figure text-[32px] font-bold leading-none text-primary tabular-nums">{v}</dt>
                    <dd className="mt-1 text-[11px] text-foreground/40">{l}</dd>
                  </div>
                ))}
              </dl>
            </div>

            {/* La card de hoy, a escala real, sin carcasa */}
            <div aria-hidden="true" className="pointer-events-none select-none">
              <div className="rounded-[24px] bg-card/60 p-4 ring-1 ring-white/5 shadow-[0_24px_64px_-16px_rgba(0,0,0,0.5)]">
                <PhoneHome plans={plans} name="Alex" />
              </div>
            </div>
          </div>
        </div>
      </div>

      {/* ══════════════════════════════════════════════════════════════════════
          MOMENTO 2 — El cronómetro de descanso
          Fondo elevado. Layout INVERTIDO — UI a la izquierda, texto a la derecha.
          El timer SVG ocupa el protagonismo visual total.
      ══════════════════════════════════════════════════════════════════════ */}
      <div className="border-t border-border/50 bg-card/40 px-6 py-24 sm:px-10 sm:py-32">
        <div className="mx-auto max-w-6xl">
          <p className="font-figure text-[clamp(80px,12vw,160px)] font-bold leading-none tracking-[-0.05em] text-foreground/[0.04] select-none" aria-hidden="true">
            02
          </p>
          <div className="-mt-6 grid items-center gap-16 sm:-mt-10 lg:grid-cols-[auto_1fr]">

            {/* Timer + chips de stats debajo */}
            <div aria-hidden="true" className="pointer-events-none select-none flex flex-col items-center gap-8">
              <RestTimerSVG />
              {/* Chips de stats — píldoras oscuras, tipografía Big Shoulders */}
              <div className="flex gap-3">
                {[["3/4", "Serie"], ["22,5 kg", "Anterior"], ["10", "Reps obj."]].map(([v, l]) => (
                  <div key={l} className="flex flex-col items-center gap-1 rounded-full border border-border/60 bg-background px-5 py-3">
                    <span className="font-figure text-[18px] font-bold leading-none tabular-nums">{v}</span>
                    <span className="text-[9px] font-bold uppercase tracking-[0.14em] text-foreground/35">{l}</span>
                  </div>
                ))}
              </div>
            </div>

            <div>
              <h2 className="text-[clamp(36px,5.5vw,64px)] font-bold leading-[1.04] tracking-[-0.04em]">
                El cronómetro
                <br />
                corre solo.
              </h2>
              <p className="mt-6 max-w-[400px] text-[17px] leading-[27px] text-foreground/50">
                Anota peso y repeticiones en el momento. El descanso empieza
                automáticamente. Sin distracciones entre serie y serie.
              </p>
              <p className="mt-5 text-[14px] leading-[22px] text-foreground/35">
                El peso de tu última sesión aparece encima del campo.
                Sin buscar, sin recordar.
              </p>
            </div>
          </div>
        </div>
      </div>

      {/* ══════════════════════════════════════════════════════════════════════
          MOMENTO 3 — La gráfica de fuerza
          Full-width. La gráfica real, no una ilustración.
          El título flota encima en texto enorme.
      ══════════════════════════════════════════════════════════════════════ */}
      <div className="border-t border-border/50 px-6 py-24 sm:px-10 sm:py-32">
        <div className="mx-auto max-w-6xl">
          <p className="font-figure text-[clamp(80px,12vw,160px)] font-bold leading-none tracking-[-0.05em] text-foreground/[0.04] select-none" aria-hidden="true">
            03
          </p>
          <div className="-mt-6 mb-12 sm:-mt-10">
            <h2 className="text-[clamp(36px,5.5vw,64px)] font-bold leading-[1.04] tracking-[-0.04em]">
              Mira cómo crece
              <br />
              tu fuerza.
            </h2>
            <p className="mt-5 max-w-[480px] text-[17px] leading-[27px] text-foreground/50">
              Cada serie registrada construye tu historial. La tendencia es matemática,
              no estimada.
            </p>
          </div>

          {/* Gráfica real — a pantalla completa dentro del contenedor */}
          <div
            aria-hidden="true"
            className="pointer-events-none select-none rounded-[24px] bg-card/60 p-6 ring-1 ring-white/5 shadow-[0_24px_64px_-16px_rgba(0,0,0,0.5)]"
          >
            <div className="mb-4 flex items-baseline justify-between">
              <div>
                <p className="text-[11px] font-bold uppercase tracking-[0.16em] text-foreground/35">Sentadilla goblet</p>
                <p className="mt-1 font-figure text-[28px] font-bold leading-none tabular-nums">
                  20 kg × 10
                  <span className="ml-3 text-[14px] font-semibold text-primary">↑ +11,1%</span>
                </p>
              </div>
              <div className="flex gap-1 text-[11px]">
                {["1M", "3M", "1A"].map((r, i) => (
                  <span key={r} className={`rounded-full px-3 py-1 ${i === 1 ? "bg-foreground/10 text-foreground" : "text-foreground/30"}`}>{r}</span>
                ))}
              </div>
            </div>
            <div className="h-56">
              <ExerciseProgressChart
                exerciseName="Sentadilla goblet"
                history={previewHistory}
                metric="bestEstimated1RmKg"
                onMetricChange={() => undefined}
                compact
              />
            </div>
          </div>
        </div>
      </div>

    </section>
  );
}
