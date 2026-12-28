import { toYmd } from "@/shared/lib/habit";

/** Próximo entreno elegido al terminar el anterior (como `NextSession` en la app). Vive en este navegador. */
const key = (userId: string) => `autopilot:next-session:${userId}`;
export const NEXT_SESSION_EVENT = "autopilot:next-session";

export function saveNextSession(userId: string, date: Date) {
  try { localStorage.setItem(key(userId), date.toISOString()); } catch { /* sin almacenamiento */ }
  window.dispatchEvent(new Event(NEXT_SESSION_EVENT));
}
export function clearNextSession(userId: string) {
  try { localStorage.removeItem(key(userId)); } catch { /* sin almacenamiento */ }
  window.dispatchEvent(new Event(NEXT_SESSION_EVENT));
}
/** La cita, si aún no ha pasado su día. */
export function readNextSession(userId: string, now: Date = new Date()): Date | null {
  try {
    const raw = localStorage.getItem(key(userId));
    const date = raw ? new Date(raw) : null;
    return date && !Number.isNaN(date.getTime()) && toYmd(date) >= toYmd(now) ? date : null;
  } catch { return null; }
}

export function dayText(date: Date, now: Date = new Date()): string {
  const tomorrow = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1);
  if (toYmd(date) === toYmd(now)) return "Hoy";
  if (toYmd(date) === toYmd(tomorrow)) return "Mañana";
  const name = date.toLocaleDateString("es-ES", { weekday: "long" });
  return `${name.charAt(0).toLocaleUpperCase("es")}${name.slice(1)} ${date.getDate()}`;
}
/** Evento de una hora con aviso media hora antes: en la web el recordatorio lo da el calendario. */
export function nextSessionICS(date: Date): string {
  const pad = (n: number) => String(n).padStart(2, "0");
  const local = (d: Date) => `${d.getFullYear()}${pad(d.getMonth() + 1)}${pad(d.getDate())}T${pad(d.getHours())}${pad(d.getMinutes())}00`;
  const stamp = `${new Date().toISOString().replace(/[-:]/g, "").slice(0, 15)}Z`;
  return [
    "BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Autopilot//Cita//ES", "BEGIN:VEVENT",
    `UID:cita-${local(date)}@autopilotplan.com`, `DTSTAMP:${stamp}`, `DTSTART:${local(date)}`,
    `DTEND:${local(new Date(date.getTime() + 3_600_000))}`, "SUMMARY:Entreno en Autopilot",
    "BEGIN:VALARM", "ACTION:DISPLAY", "DESCRIPTION:Hoy entrenas", "TRIGGER:-PT30M", "END:VALARM",
    "END:VEVENT", "END:VCALENDAR",
  ].join("\r\n");
}
export function addToCalendar(date: Date) {
  const url = URL.createObjectURL(new Blob([nextSessionICS(date)], { type: "text/calendar;charset=utf-8" }));
  const link = document.createElement("a");
  link.href = url;
  link.download = "entreno-autopilot.ics";
  link.click();
  URL.revokeObjectURL(url);
}

/** «Mañana, 18:00» o «Jueves 31, 18:00». */
export const sessionText = (date: Date) =>
  `${dayText(date)}, ${date.toLocaleTimeString("es-ES", { hour: "2-digit", minute: "2-digit" })}`;
