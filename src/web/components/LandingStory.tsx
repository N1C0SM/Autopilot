import { usePlanAvailability } from "@/shared/lib/planCatalog";
import { PhoneHome } from "@/web/components/PublicPhone";
import { PublicProgressScreen } from "@/web/components/PublicAppScreen";
import ExerciseProgressChart from "@/app/components/dashboard/ExerciseProgressChart";
import { previewHistory } from "@/web/components/previewData";

// ─── Cronómetro de descanso ────────────────────────────────────────────────────
// SVG real. No ilustración. El aro dorado con la cifra protagonista.

function RestTimer() {
  const r = 88;
  const circ = 2 * Math.PI * r;
  const fill = 0.60;

  return (
    <div className="relative mx-auto w-[240px] select-none" aria-hidden="true">
      <svg viewBox="0 0 240 240" fill="none">
        {/* Track tenue */}
        <circle cx="120" cy="120" r={r} stroke="hsl(var(--border))" strokeWidth="3" />
        {/* Aro dorado */}
        <circle
          cx="120" cy="120" r={r}
          stroke="hsl(var(--primary))"
          strokeWidth="3.5"
          strokeLinecap="round"
          strokeDasharray={`${circ * fill} ${circ * (1 - fill)}`}
          transform="rotate(-90 120 120)"
        />
      </svg>
      <div className="absolute inset-0 flex flex-col items-center justify-center gap-0.5">
        <span className="text-[9px] font-bold uppercase tracking-[0.2em] text-foreground/35">Descanso</span>
        <span className="font-figure text-[56px] font-bold leading-none tracking-[-0.045em] tabular-nums">1:45</span>
        <span className="text-[12px] text-foreground/30">de 2:30</span>
      </div>
    </div>
  );
}

// ─── SECCIÓN COMPLETA ─────────────────────────────────────────────────────────
// Tres momentos. Tres tratamientos distintos. Sin estructura predecible.

export default function LandingStory() {
  const plans = usePlanAvailability();

  return (
    <section id="funciones" aria-label="Autopilot en acción" className="scroll-mt-20">

      {/* ══════════════════════════════════════════════════════════════════════
          MOMENTO A — La sesión de hoy
          Texto a izquierda, UI a derecha SIN marco.
          Sin número. La diferencia es el layout y el peso visual.
      ══════════════════════════════════════════════════════════════════════ */}
      <div className="border-t border-border/40 px-6 py-24 sm:px-10 sm:py-32">
        <div className="mx-auto grid max-w-6xl items-center gap-16 lg:grid-cols-[1fr_400px]">

          <div className="max-w-[520px]">
            {/* Micro-etiqueta técnica — no eyebrow decorativo */}
            <p className="text-[11px] font-bold uppercase tracking-[0.2em] text-foreground/35">
              Pantalla de inicio
            </p>
            <h2 className="mt-4 text-[clamp(34px,5vw,56px)] font-bold leading-[1.04] tracking-[-0.04em]">
              Siempre sabes
              <br />
              qué toca.
            </h2>
            <p className="mt-5 max-w-[420px] text-[17px] leading-[27px] text-foreground/50">
              Tu semana, la sesión de hoy, calorías y proteína. Una pantalla,
              cero tiempo perdido buscando qué hacer.
            </p>

            {/* Tres hechos técnicos — sin bullets, sin iconos decorativos */}
            <div className="mt-10 grid grid-cols-3 divide-x divide-border/40 border-y border-border/40 py-5">
              {[
                { v: "7",  l: "días planificados" },
                { v: "1",  l: "pantalla de inicio" },
                { v: "∞",  l: "sesiones guardadas" },
              ].map(({ v, l }) => (
                <div key={l} className="px-5 first:pl-0 last:pr-0">
                  <p className="font-figure text-[32px] font-bold leading-none text-primary tabular-nums">{v}</p>
                  <p className="mt-1 text-[11px] text-foreground/35">{l}</p>
                </div>
              ))}
            </div>
          </div>

          {/* La card real, sin carcasa, con sombra de profundidad */}
          <div aria-hidden="true" className="pointer-events-none select-none">
            <div className="rounded-[24px] bg-card/70 p-4 shadow-[0_24px_64px_-16px_rgba(0,0,0,0.5)] ring-1 ring-white/[0.05]">
              <PhoneHome plans={plans} name="Alex" />
            </div>
          </div>
        </div>
      </div>

      {/* ══════════════════════════════════════════════════════════════════════
          MOMENTO B — El cronómetro de descanso
          Fondo elevado. Layout INVERTIDO.
          El timer ocupa todo el peso visual izquierdo.
          El texto, derecha, explica con precisión técnica.
      ══════════════════════════════════════════════════════════════════════ */}
      <div className="border-t border-border/40 bg-card/30 px-6 py-24 sm:px-10 sm:py-32">
        <div className="mx-auto grid max-w-6xl items-center gap-16 lg:grid-cols-[auto_1fr]">

          {/* Timer + chips — el elemento visual protagonista */}
          <div aria-hidden="true" className="pointer-events-none flex select-none flex-col items-center gap-8">
            <RestTimer />
            {/* Chips de stats debajo del aro */}
            <div className="flex gap-2">
              {[
                { v: "3/4",     l: "Serie" },
                { v: "22,5 kg", l: "Anterior" },
                { v: "10",      l: "Reps obj." },
              ].map(({ v, l }) => (
                <div key={l} className="flex flex-col items-center gap-1 rounded-full border border-border/50 bg-background px-4 py-3">
                  <span className="font-figure text-[17px] font-bold leading-none tabular-nums">{v}</span>
                  <span className="text-[9px] font-bold uppercase tracking-[0.12em] text-foreground/30">{l}</span>
                </div>
              ))}
            </div>
          </div>

          {/* Texto técnico — no copy de marketing */}
          <div className="max-w-[460px]">
            <p className="text-[11px] font-bold uppercase tracking-[0.2em] text-foreground/35">
              Mientras entrenas
            </p>
            <h2 className="mt-4 text-[clamp(34px,5vw,56px)] font-bold leading-[1.04] tracking-[-0.04em]">
              El cronómetro
              <br />
              corre solo.
            </h2>
            <p className="mt-5 text-[17px] leading-[27px] text-foreground/50">
              Marcas la serie. El descanso empieza. El peso que levantaste
              la última vez aparece encima del campo antes de que lo busques.
            </p>
            <p className="mt-5 text-[14px] leading-[23px] text-foreground/30">
              Sin depender de lo que recuerdes al salir del gimnasio.
              Cada serie queda registrada en el momento.
            </p>
          </div>
        </div>
      </div>

      {/* ══════════════════════════════════════════════════════════════════════
          MOMENTO C — La gráfica de fuerza
          Full-width. Gráfica real, no ilustración.
          Título encima, alineado a la izquierda del contenedor.
          El gráfico habla solo.
      ══════════════════════════════════════════════════════════════════════ */}
      <div className="border-t border-border/40 px-6 py-24 sm:px-10 sm:py-32">
        <div className="mx-auto max-w-6xl">

          {/* Título + descripción — ancho 50% del contenedor en desktop */}
          <div className="mb-12 max-w-[520px]">
            <p className="text-[11px] font-bold uppercase tracking-[0.2em] text-foreground/35">
              Seguimiento de fuerza
            </p>
            <h2 className="mt-4 text-[clamp(34px,5vw,56px)] font-bold leading-[1.04] tracking-[-0.04em]">
              Mira cómo crece
              <br />
              tu fuerza.
            </h2>
            <p className="mt-5 text-[17px] leading-[27px] text-foreground/50">
              Cada serie registrada construye un historial matemático.
              La tendencia no es una estimación — son tus propios números.
            </p>
          </div>

          {/* Gráfica real a pantalla completa */}
          <div
            aria-hidden="true"
            className="pointer-events-none select-none rounded-[24px] bg-card/70 p-6 shadow-[0_24px_64px_-16px_rgba(0,0,0,0.5)] ring-1 ring-white/[0.05]"
          >
            {/* Cabecera del gráfico — como en la app */}
            <div className="mb-5 flex items-baseline justify-between">
              <div>
                <p className="text-[11px] font-bold uppercase tracking-[0.16em] text-foreground/30">
                  Sentadilla goblet
                </p>
                <p className="mt-1 font-figure text-[26px] font-bold leading-none tabular-nums">
                  20 kg × 10
                  <span className="ml-3 text-[13px] font-semibold text-primary">↑ +11%</span>
                </p>
              </div>
              <div className="flex gap-1">
                {["1M", "3M", "1A"].map((r, i) => (
                  <span
                    key={r}
                    className={`rounded-full px-3 py-1 text-[11px] font-semibold ${
                      i === 1
                        ? "bg-foreground/10 text-foreground"
                        : "text-foreground/25"
                    }`}
                  >
                    {r}
                  </span>
                ))}
              </div>
            </div>
            <div className="h-64">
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
