import { useMemo, useRef, useState, type ReactNode } from "react";
import { ChevronLeft, ChevronRight, Flame, Snowflake } from "lucide-react";
import { addDays, habitStreak, mondayKey, toYmd, type HabitStreak } from "@/shared/lib/habit";
import { hapticSelection } from "@/shared/lib/native";
import { cn } from "@/shared/lib/utils";

const LETTERS = ["L", "M", "X", "J", "V", "S", "D"];

const message = (streak: HabitStreak) => {
  if (streak.weeks === 0) return "Entrena esta semana y enciéndela.";
  if (streak.trainedThisWeek) return "Esta semana ya cuenta.";
  return streak.freezeAvailable ? "Entrena antes del domingo. Si no puedes, te salva el comodín." : "Entrena antes del domingo para no perderla.";
};

/** La racha tal y como se ve en Progreso y en su hoja de Hoy: la cifra y su calendario (`StreakSummary` en la app). */
export function StreakSummary({ days, children }: { days: ReadonlySet<string>; /** El calendario con sus entrenos; sin él, solo los días. */ children?: ReactNode }) {
  const streak = useMemo(() => habitStreak(days), [days]);
  return (
    <div className="flex flex-col gap-5">
      <div className="flex items-start gap-3">
        <div className="min-w-0 flex-1">
          <p className="flex flex-wrap items-baseline gap-x-2">
            <span className="type-figure text-[41px] leading-none tabular-nums">{streak.weeks}</span>
            <span className="type-title3 font-normal text-muted-foreground">{streak.weeks === 1 ? "semana seguida" : "semanas seguidas"}</span>
          </p>
          <p className="mt-1.5 type-subhead text-muted-foreground">{message(streak)}</p>
        </div>
        <Flame className={cn("mt-2.5 h-9 w-9 shrink-0", streak.trainedThisWeek ? "fill-[hsl(var(--data-flame))] text-[hsl(var(--data-flame))]" : "text-muted-foreground/50")} strokeWidth={1.5} aria-hidden="true" />
      </div>
      {children ?? <StreakCalendar days={days} frozen={streak.frozen} />}
    </div>
  );
}

/**
 * El mes de la racha: cada semana con entreno queda unida por una banda, los días entrenados van en dorado
 * y la semana que salvó el comodín, en gris.
 */
export function StreakCalendar({ days, frozen, selected, onSelect }: { selected?: string | null; days: ReadonlySet<string>; frozen: string[]; /** Los días entrenados se pueden tocar. */ onSelect?: (day: string) => void }) {
  const [offset, setOffset] = useState(0);
  const touch = useRef<{ x: number; y: number } | null>(null);
  const trained = useMemo(() => new Set([...days].map(mondayKey)), [days]);
  const today = new Date();
  const todayKey = toYmd(today);
  const month = new Date(today.getFullYear(), today.getMonth() + offset, 1, 12);
  const count = new Date(month.getFullYear(), month.getMonth() + 1, 0).getDate();
  const lead = (month.getDay() + 6) % 7;
  const cells: (Date | null)[] = [...Array<null>(lead).fill(null), ...Array.from({ length: count }, (_, i) => addDays(i, month))];
  while (cells.length % 7) cells.push(null);
  const weeks = Array.from({ length: cells.length / 7 }, (_, i) => cells.slice(i * 7, i * 7 + 7));
  const total = cells.filter((date) => date && days.has(toYmd(date))).length;
  const name = month.toLocaleDateString("es-ES", { month: "long" });
  const move = (step: number) => {
    if (offset + step > 0) return;
    void hapticSelection();
    setOffset(offset + step);
  };
  const saved = weeks.some((week) => frozen.includes(mondayKey(toYmd(week.find((date) => date) as Date))));

  return (
    <div
      onTouchStart={(e) => { touch.current = { x: e.touches[0].clientX, y: e.touches[0].clientY }; }}
      onTouchEnd={(e) => {
        const start = touch.current;
        touch.current = null;
        if (!start) return;
        const dx = e.changedTouches[0].clientX - start.x;
        const dy = e.changedTouches[0].clientY - start.y;
        if (Math.abs(dx) > 50 && Math.abs(dx) > Math.abs(dy) * 2) move(dx < 0 ? 1 : -1);
      }}
    >
      <div className="flex items-center">
        <p className="min-w-0 flex-1" aria-live="polite">
          <span className="block type-headline">{name.charAt(0).toUpperCase() + name.slice(1)} {month.getFullYear()}</span>
          <span className="block type-footnote tabular-nums text-muted-foreground">{total} {total === 1 ? "entreno" : "entrenos"}</span>
        </p>
        <button type="button" aria-label="Mes anterior" onClick={() => move(-1)} className="flex h-11 w-11 items-center justify-center transition-opacity active:opacity-60">
          <ChevronLeft className="h-5 w-5" strokeWidth={2.25} aria-hidden="true" />
        </button>
        <button type="button" aria-label="Mes siguiente" disabled={offset === 0} onClick={() => move(1)} className="-mr-3 flex h-11 w-11 items-center justify-center transition-opacity active:opacity-60 disabled:opacity-30">
          <ChevronRight className="h-5 w-5" strokeWidth={2.25} aria-hidden="true" />
        </button>
      </div>
      <div aria-hidden="true" className="mt-2 grid grid-cols-7 text-center type-footnote text-muted-foreground">
        {LETTERS.map((letter) => <span key={letter}>{letter}</span>)}
      </div>
      <div className="mt-2 flex flex-col gap-1.5">
        {weeks.map((week, row) => {
          const first = week.findIndex((date) => date);
          const length = week.filter((date) => date).length;
          const key = mondayKey(toYmd(week[first] as Date));
          const on = trained.has(key);
          const ice = frozen.includes(key);
          return (
            <div key={row} className="relative grid h-9 grid-cols-7">
              {(on || ice) && (
                <span
                  aria-hidden="true"
                  className={cn("absolute inset-y-0 rounded-full", "bg-secondary")}
                  // La banda abraza los círculos: media celda menos medio círculo por cada lado.
                  style={{ left: `calc(${((first + 0.5) / 7) * 100}% - 18px)`, right: `calc(${((7 - first - length + 0.5) / 7) * 100}% - 18px)` }}
                />
              )}
              {week.map((date, i) => {
                if (!date) return <span key={i} />;
                const day = toYmd(date);
                const done = days.has(day);
                const Cell = done && onSelect ? "button" : "span";
                return (
                  <Cell
                    key={i}
                    {...(done && onSelect ? {
                      type: "button" as const,
                      "aria-pressed": day === selected,
                      "aria-label": `${date.toLocaleDateString("es-ES", { day: "numeric", month: "long" })}, ver el entreno`,
                      onClick: () => { void hapticSelection(); onSelect(day); },
                    } : {})}
                    className={cn(
                      Cell === "button" && "!rounded-full after:absolute after:-inset-1 transition-opacity active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring",
                      "relative mx-auto flex h-9 w-9 items-center justify-center rounded-full type-subhead tabular-nums",
                      done ? "bg-[hsl(var(--brand))] font-semibold text-background" : day > todayKey && "text-muted-foreground/50",
                      day === selected && "shadow-[0_0_0_2px_hsl(var(--card)),0_0_0_4px_hsl(var(--foreground))]",
                      day === todayKey && !done && "font-semibold shadow-[inset_0_0_0_1.5px_hsl(var(--foreground))]",
                    )}
                  >
                    {date.getDate()}{done && <span className="sr-only">, entrenaste</span>}
                  </Cell>
                );
              })}
            </div>
          );
        })}
      </div>
      {saved && (
        <p className="mt-3 flex items-center gap-2 type-footnote text-muted-foreground"><Snowflake className="h-3.5 w-3.5" aria-hidden="true" /> El comodín salvó esa semana</p>
      )}
    </div>
  );
}
