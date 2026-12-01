import { useState } from "react";
import { usePlanAvailability } from "@/shared/lib/planCatalog";
import { PhoneHome } from "@/web/components/PublicPhone";
import { PublicProgressScreen } from "@/web/components/PublicAppScreen";

// ─── Chapter B: Rest timer ───────────────────────────────────────────────────

const TIMER_RADIUS = 68;
const TIMER_CIRCUMFERENCE = 2 * Math.PI * TIMER_RADIUS;
const TIMER_PROGRESS = 0.62; // 1:45 of a 2:30 rest

function RestTimer() {
  const offset = TIMER_CIRCUMFERENCE * (1 - TIMER_PROGRESS);
  return (
    <div className="flex flex-col items-center gap-6">
      {/* Circular arc */}
      <div className="relative">
        <svg
          width="180"
          height="180"
          viewBox="0 0 180 180"
          aria-hidden="true"
          className="-rotate-90"
        >
          <circle
            cx="90"
            cy="90"
            r={TIMER_RADIUS}
            fill="none"
            strokeWidth="4"
            className="stroke-border"
          />
          <circle
            cx="90"
            cy="90"
            r={TIMER_RADIUS}
            fill="none"
            strokeWidth="4"
            strokeLinecap="round"
            className="stroke-primary transition-all duration-300"
            strokeDasharray={TIMER_CIRCUMFERENCE}
            strokeDashoffset={offset}
          />
        </svg>
        {/* Center content */}
        <div className="absolute inset-0 flex flex-col items-center justify-center rotate-0">
          <p className="text-[9px] font-bold uppercase tracking-[0.2em] text-primary">Descanso</p>
          <p className="font-figure text-[52px] font-bold leading-none tracking-[-0.04em] tabular-nums">
            1:45
          </p>
        </div>
      </div>

      {/* Stat chips */}
      <div className="flex gap-3">
        {[
          { label: "Serie", value: "3/4" },
          { label: "Peso", value: "22,5 kg" },
          { label: "Reps", value: "10" },
        ].map((chip) => (
          <div
            key={chip.label}
            className="flex flex-col items-center gap-1 rounded-full border border-border bg-card px-5 py-3"
          >
            <span className="text-[9px] font-bold uppercase tracking-[0.16em] text-muted-foreground">
              {chip.label}
            </span>
            <span className="font-figure text-[20px] font-bold leading-none tabular-nums">
              {chip.value}
            </span>
          </div>
        ))}
      </div>
    </div>
  );
}

// ─── Today card (Chapter A) ──────────────────────────────────────────────────

function TodayCard() {
  const plans = usePlanAvailability();
  return (
    <div className="w-full max-w-[360px]">
      <PhoneHome plans={plans} name="Alex" />
    </div>
  );
}

// ─── Main export ─────────────────────────────────────────────────────────────

export default function LandingStory() {
  const [_tab, _setTab] = useState("home");

  return (
    <section
      id="funciones"
      aria-labelledby="story-title"
      className="scroll-mt-20 overflow-hidden"
    >
      {/* ── Chapter A: La sesión de hoy ── */}
      <div className="border-t border-border px-5 py-20 sm:px-8 sm:py-28">
        <div className="mx-auto grid max-w-6xl items-center gap-12 lg:grid-cols-[1fr_auto]">
          <div className="max-w-[520px]">
            <p className="text-[10px] font-bold uppercase tracking-[0.2em] text-primary">
              01 — Tu día
            </p>
            <h2
              id="story-title"
              className="mt-4 text-[42px] font-bold leading-[1.04] tracking-[-0.04em] sm:text-[56px]"
            >
              Siempre sabes
              <br />
              qué toca.
            </h2>
            <p className="mt-5 text-[17px] leading-[26px] text-muted-foreground">
              Tu semana de entrenamiento, la sesión de hoy y tus básicos de
              nutrición, en una sola pantalla. Sin buscar, sin improvisar.
            </p>
            <ul className="mt-8 space-y-3 border-t border-border pt-6">
              {[
                "La próxima sesión siempre visible",
                "Semana actual con progreso real",
                "Calorías y proteína del día",
              ].map((item) => (
                <li
                  key={item}
                  className="flex items-center gap-3 text-[14px] text-muted-foreground"
                >
                  <span
                    aria-hidden="true"
                    className="h-px w-5 shrink-0 bg-primary"
                  />
                  {item}
                </li>
              ))}
            </ul>
          </div>

          {/* Today card — no phone shell, real scale */}
          <div
            aria-hidden="true"
            className="pointer-events-none select-none"
          >
            <TodayCard />
          </div>
        </div>
      </div>

      {/* ── Chapter B: En el entreno ── */}
      <div className="border-t border-border bg-card px-5 py-20 sm:px-8 sm:py-28">
        <div className="mx-auto grid max-w-6xl items-center gap-12 lg:grid-cols-[auto_1fr]">
          {/* Rest timer — editorial centrepiece */}
          <div
            aria-hidden="true"
            className="pointer-events-none flex justify-center select-none lg:justify-start"
          >
            <RestTimer />
          </div>

          <div className="max-w-[480px]">
            <p className="text-[10px] font-bold uppercase tracking-[0.2em] text-primary">
              02 — En el entreno
            </p>
            <h2 className="mt-4 text-[42px] font-bold leading-[1.04] tracking-[-0.04em] sm:text-[56px]">
              Registra cada
              <br />
              serie.
            </h2>
            <p className="mt-5 text-[17px] leading-[26px] text-muted-foreground">
              El cronómetro corre solo. Anota peso y repeticiones en el
              momento — sin depender de lo que recuerdes al salir del gimnasio.
            </p>
            <p className="mt-6 text-[15px] leading-[22px] text-muted-foreground">
              Cada serie registrada alimenta tu historial. Con el tiempo, los
              números hablan solos.
            </p>
          </div>
        </div>
      </div>

      {/* ── Chapter C: Tu progreso ── */}
      <div className="border-t border-border px-5 py-20 sm:px-8 sm:py-28">
        <div className="mx-auto grid max-w-6xl items-start gap-12 lg:grid-cols-[1fr_1fr]">
          <div className="max-w-[460px]">
            <p className="text-[10px] font-bold uppercase tracking-[0.2em] text-primary">
              03 — Tu progreso
            </p>
            <h2 className="mt-4 text-[42px] font-bold leading-[1.04] tracking-[-0.04em] sm:text-[56px]">
              Mira cómo
              <br />
              evoluciona
              <br />
              tu fuerza.
            </h2>
            <p className="mt-5 text-[17px] leading-[26px] text-muted-foreground">
              Cada registro construye tu historial. La gráfica muestra la
              tendencia real, no solo el último entreno.
            </p>
            <p className="mt-5 text-[15px] leading-[22px] text-muted-foreground">
              Fuerza, volumen, récords personales. Ver el progreso cambia cómo
              entrenas.
            </p>
          </div>

          {/* Real progress screen, no phone shell */}
          <div
            aria-hidden="true"
            className="pointer-events-none select-none rounded-[28px] bg-card p-5"
          >
            <PublicProgressScreen />
          </div>
        </div>
      </div>
    </section>
  );
}
