import { useEffect, useState } from "react";
import { BellRing, CalendarDays } from "lucide-react";
import { hapticSelection } from "@/shared/lib/native";
import { cn } from "@/shared/lib/utils";
import { addToCalendar, clearNextSession, dayText, NEXT_SESSION_EVENT, readNextSession, saveNextSession, sessionText } from "@/shared/lib/nextSession";

/** «¿Cuándo vuelves?» al terminar: un toque en el día deja la cita puesta (en el iPhone, además, avisa). */
export function NextSessionPicker({ userId }: { userId: string }) {
  const [time, setTime] = useState("18:00");
  const [chosen, setChosen] = useState<number | null>(null);
  const now = new Date();
  const dateFor = (offset: number, at: string) => {
    const [h, m] = at.split(":").map(Number);
    return new Date(now.getFullYear(), now.getMonth(), now.getDate() + offset, h || 0, m || 0);
  };
  const commit = (offset: number, at: string) => {
    void hapticSelection();
    setChosen(offset);
    saveNextSession(userId, dateFor(offset, at));
  };
  return (
    <section aria-label="Próximo entreno" className="surface-card p-4">
      <div className="flex items-center justify-between gap-3">
        <h3 className="type-headline">¿Cuándo vuelves?</h3>
        <input
          type="time"
          aria-label="Hora"
          value={time}
          onChange={(event) => {
            if (!event.target.value) return;
            setTime(event.target.value);
            if (chosen !== null) commit(chosen, event.target.value);
          }}
          className="h-11 rounded-full bg-secondary px-4 type-subhead tabular-nums"
        />
      </div>
      <div className="no-scrollbar mt-2.5 flex gap-2 overflow-x-auto">
        {[1, 2, 3, 4, 5].map((offset) => (
          <button
            key={offset}
            type="button"
            aria-pressed={chosen === offset}
            onClick={() => commit(offset, time)}
            className={cn("min-h-11 shrink-0 whitespace-nowrap rounded-full px-4 type-subhead font-semibold", chosen === offset ? "bg-primary text-primary-foreground" : "bg-secondary")}
          >
            {dayText(dateFor(offset, time))}
          </button>
        ))}
      </div>
      {chosen !== null && (
        <div className="mt-1 flex items-center justify-between gap-3">
          <p role="status" className="type-footnote text-muted-foreground">{sessionText(dateFor(chosen, time))}. Apuntado.</p>
          <button type="button" onClick={() => addToCalendar(dateFor(chosen, time))} className="flex min-h-11 shrink-0 items-center gap-1.5 type-footnote font-semibold text-primary">
            <BellRing className="h-4 w-4" aria-hidden="true" /> Avisarme
          </button>
        </div>
      )}
    </section>
  );
}

/** La cita puesta, en Hoy. La de hoy desaparece en cuanto entrenas. */
export function NextSessionRow({ userId, completedToday }: { userId: string; completedToday: boolean }) {
  const [date, setDate] = useState(() => readNextSession(userId));
  useEffect(() => {
    const refresh = () => setDate(readNextSession(userId));
    refresh();
    window.addEventListener(NEXT_SESSION_EVENT, refresh);
    return () => window.removeEventListener(NEXT_SESSION_EVENT, refresh);
  }, [userId]);
  if (!date || (completedToday && dayText(date) === "Hoy")) return null;
  return (
    <div className="surface-card flex items-center gap-3 px-4 py-2 lg:col-span-2">
      <CalendarDays className="h-[18px] w-[18px] shrink-0 text-primary" aria-hidden="true" />
      <p className="min-w-0 flex-1">
        <span className="block type-footnote text-muted-foreground">Próximo entreno</span>
        <span className="block truncate type-body font-semibold">{sessionText(date)}</span>
      </p>
      <button type="button" onClick={() => { void hapticSelection(); clearNextSession(userId); }} className="min-h-11 px-2 type-subhead text-muted-foreground">
        Quitar
      </button>
    </div>
  );
}
