import { useBrandPhotos } from "@/shared/lib/brandPhotos";
import athletePhoto from "@/shared/assets/landing/hero-athlete.jpg";
import { useState, type ReactNode } from "react";
import { Bell, Play, Plus, type LucideIcon } from "lucide-react";
import type { PlanAvailability } from "@/shared/lib/planCatalogCore";
import { TABS as APP_TABS } from "@/app/components/mobile/MobileTabBar";
import { cn } from "@/shared/lib/utils";

/**
 * Piezas del móvil de la web pública. `PhoneShot` pinta capturas REALES de la app
 * (las de `public/app-shots/`); el resto (PhoneHome, PhoneTabBar…) son la demo interactiva
 * con el mismo diseño que la app (HomeOverview, FloatingMobileNav). Datos de ejemplo, sin red.
 */

export function PhoneFrame({ children, className, screenClassName, chrome = true }: { children: ReactNode; className?: string; screenClassName?: string; chrome?: boolean }) {
  return (
    <div className={cn("relative mx-auto w-full max-w-[22rem] rounded-[3.25rem] border border-[#D1D1D6] bg-white p-[3px] shadow-[0_2px_14px_-2px_rgba(0,0,0,0.12)] dark:border-white/10 dark:bg-[#121214] dark:shadow-[inset_0_1px_0_rgba(255,255,255,0.16),0_16px_40px_-18px_rgba(0,0,0,0.9)]", className)}>
      {/* Botones laterales: simulación del bisel físico del iPhone — colores intencionales, no tokens. */}
      <span aria-hidden className="absolute -left-[2px] top-24 h-8 w-[3px] rounded-l-md bg-[#D1D1D6] dark:bg-[#3A3A3C]" />
      <span aria-hidden className="absolute -left-[2px] top-36 h-12 w-[3px] rounded-l-md bg-[#D1D1D6] dark:bg-[#3A3A3C]" />
      <span aria-hidden className="absolute -left-[2px] top-52 h-12 w-[3px] rounded-l-md bg-[#D1D1D6] dark:bg-[#3A3A3C]" />
      <span aria-hidden className="absolute -right-[2px] top-40 h-16 w-[3px] rounded-r-md bg-[#D1D1D6] dark:bg-[#3A3A3C]" />
      <div className={cn("relative flex flex-col overflow-hidden rounded-[3rem] bg-background", screenClassName)}>
        {chrome && <div aria-hidden className="flex shrink-0 items-center justify-between px-8 pb-1 pt-4 type-subhead font-semibold">
          <span>9:41</span>
          <span className="flex items-center gap-1.5">
            <svg viewBox="0 0 16 12" className="h-3 w-4 fill-current"><rect x="0" y="7" width="3" height="5" rx="0.5" /><rect x="4.5" y="5" width="3" height="7" rx="0.5" /><rect x="9" y="2.5" width="3" height="9.5" rx="0.5" /><rect x="13" y="0" width="3" height="12" rx="0.5" /></svg>
            <svg viewBox="0 0 24 12" className="h-3 w-6"><rect x="0.5" y="0.5" width="20" height="11" rx="3" fill="none" stroke="currentColor" strokeOpacity="0.4" /><rect x="2" y="2" width="15" height="8" rx="1.5" fill="currentColor" /><rect x="22" y="4" width="2" height="4" rx="1" fill="currentColor" fillOpacity="0.4" /></svg>
          </span>
        </div>}
        {children}
        <span aria-hidden className="absolute bottom-1.5 left-1/2 h-1 w-28 -translate-x-1/2 rounded-full bg-foreground/30" />
      </div>
    </div>
  );
}

/** Campana y avatar arriba a la derecha, como la cabecera de la app (`MobileHeader`). */
export function PhoneAppBar({ avatar, quickMenu = false }: { avatar: ReactNode; quickMenu?: boolean }) {
  return (
    <div aria-hidden className="flex h-11 shrink-0 items-center justify-end px-3">
      <span className="mr-auto" />
      {quickMenu && <span className="flex h-11 w-11 items-center justify-center"><Plus className="h-[18px] w-[18px]" strokeWidth={1.6} /></span>}
      <span className="flex h-11 w-11 items-center justify-center"><Bell className="h-[17px] w-[17px]" strokeWidth={1.5} /></span>
      <span className="flex h-11 w-11 items-center justify-center">
        <span className="flex h-[30px] w-[30px] items-center justify-center overflow-hidden rounded-full bg-secondary type-footnote font-semibold ring-1 ring-foreground/15">{avatar}</span>
      </span>
    </div>
  );
}

export type PhoneTab = { key: string; label: string; icon: import("react").ComponentType<{ className?: string; strokeWidth?: number | string }> };

/** Navegación del mock con las mismas pestañas y el mismo realce que la app móvil. */
export function PhoneTabBar({ tabs, active, onSelect, label = "Secciones de la demo", disabled = false }: { tabs: readonly PhoneTab[]; active: string; onSelect: (key: string) => void; label?: string; disabled?: boolean }) {
  return (
    <nav className="absolute inset-x-0 bottom-2 z-10 px-3" role="group" aria-label={label}>
      <ul className="mx-auto flex h-[62px] max-w-[32.5rem] items-stretch rounded-full border border-white/[0.1] bg-[hsl(var(--card)/0.82)] p-1.5 shadow-[0_8px_24px_rgba(0,0,0,0.38)] backdrop-blur-xl">
        {tabs.map(({ key, label: text, icon }) => {
          const isActive = active === key;
          const app = APP_TABS.find((tab) => tab.key === key);
          const Icon = app?.icon ?? icon;
          const ActiveIcon = app?.activeIcon;
          return (
            <li key={key} className="min-w-0 flex-1">
              <button type="button" aria-pressed={isActive} onClick={() => onSelect(key)} disabled={disabled}
                className={cn("relative flex h-full w-full flex-col items-center justify-center gap-0.5 px-0.5 transition-transform duration-150 ease-out active:scale-[0.94]", isActive ? "text-foreground" : "text-foreground/70")}>
                {isActive && <span aria-hidden="true" className="gold-glass absolute inset-y-0 inset-x-1.5 rounded-[20px]" />}
                <span className="relative flex h-7 items-center justify-center">
                  {isActive && ActiveIcon ? <ActiveIcon className="h-[22px] w-[22px]" /> : <Icon className="h-[22px] w-[22px]" strokeWidth={1.5} aria-hidden="true" />}
                </span>
                <span className="relative max-w-full truncate px-0.5 text-[10.5px] font-medium tracking-[0.01em]">{text}</span>
              </button>
            </li>
          );
        })}
      </ul>
    </nav>
  );
}

/** Sesión de ejemplo de los móviles; la misma del tracker de la demo (3 ejercicios × 3 series, 90 s). */
export const DEMO_SESSION = { title: "Cuerpo completo", focus: "Piernas, espalda y pecho", exercises: 3, series: 9, minutes: 20 };

/** Rutina de ejemplo en orden (sin días de la semana): la 1 hecha y la 2 es la siguiente. */
export const DEMO_ROUTINE = [
  { name: "Pierna", focus: "Cuádriceps, femoral y glúteo", done: true },
  { name: DEMO_SESSION.title, focus: DEMO_SESSION.focus, done: false },
  { name: "Torso", focus: "Pecho, espalda y hombros", done: false },
];

interface PhoneHomeProps {
  plans: PlanAvailability;
  /** Render the title as a heading (the interactive demo) instead of plain text (the hero picture). */
  heading?: boolean;
  onSession?: () => void;
  onNutrition?: () => void;
  onProgress?: () => void;
  name?: string;
  /** Hoy de la web ancha y de la app de Mac: la misma columna del iPhone, más grande (las clases `sm:` de HomeOverview, sin depender de la ventana). */
  wide?: boolean;
}

/** La semana en curso (lunes a domingo) con hoy marcado y un día ya entrenado, como la tira de «Hoy». */
function demoWeek() {
  const now = new Date();
  const monday = new Date(now.getFullYear(), now.getMonth(), now.getDate() - ((now.getDay() + 6) % 7));
  const today = (now.getDay() + 6) % 7;
  return ["L", "M", "X", "J", "V", "S", "D"].map((letter, index) => ({
    letter,
    day: new Date(monday.getFullYear(), monday.getMonth(), monday.getDate() + index).getDate(),
    isToday: index === today,
    // La sesión hecha de la rutina de ejemplo: dos días antes de hoy (o ninguna si la semana acaba de empezar).
    trained: today >= 2 && index === today - 2,
  }));
}

/**
 * «Hoy» de la app con datos de ejemplo y el mismo diseño que `HomeOverview` (rediseño 12-2026):
 * la fecha y «HOLA» condensado, la semana con la raya dorada, la tarjeta de la sesión a sangre con
 * el botón dorado a todo el ancho y las tres cifras del día entre filos. Sin red ni cuentas.
 */
export function PhoneHome({ heading, onSession, onNutrition, name, wide = false }: PhoneHomeProps) {
  useBrandPhotos();
  const Title = heading ? "h2" : "p";
  const done = DEMO_ROUTINE.filter((session) => session.done).length;
  const date = new Intl.DateTimeFormat("es-ES", { weekday: "long", day: "numeric", month: "long" }).format(new Date());
  const card = (
    <>
      <span aria-hidden="true" className="absolute inset-0">
        <img src={athletePhoto} alt="" loading="lazy" decoding="async" className="h-full w-full object-cover object-[60%_25%]" />
        <span className="absolute inset-0 bg-gradient-to-t from-black via-black/70 to-black/5" />
      </span>
      <span className={cn("relative flex min-w-0 flex-1 flex-col justify-end px-5 pb-[84px] pt-6", wide && "px-7")}>
        <span className="type-kicker text-primary">Sesión de hoy</span>
        <span className={cn("mt-2 line-clamp-2 font-figure text-[28px] font-bold leading-[1.05] text-white", wide && "text-[45px]")}>{DEMO_SESSION.title}</span>
        <span className="mt-1 line-clamp-2 type-subhead text-white/75">{DEMO_SESSION.focus}</span>
        <span className="mt-1 type-footnote tabular-nums text-white/60">{`${DEMO_SESSION.minutes} min · ${DEMO_SESSION.exercises} ejercicios`}</span>
      </span>
      <span aria-hidden="true" className={cn("btn-gold absolute inset-x-5 bottom-5 flex h-12 items-center justify-center gap-2 rounded-[10px] bg-primary type-headline text-primary-foreground", wide && "inset-x-7")}>
        <Play className="h-4 w-4 fill-current" strokeWidth={0} />
        Empezar
      </span>
    </>
  );
  const cardClass = cn("dark relative flex min-h-[300px] w-full overflow-hidden rounded-sheet bg-black text-left", wide && "min-h-[340px]");
  const figure = (label: string, value: string, unit: string, progress: number, onClick?: () => void) => {
    const Tile = onClick ? "button" : "span";
    return (
      <Tile {...(onClick ? { type: "button" as const, onClick, "aria-label": `${label}: ${value} ${unit}` } : {})} className="surface-card flex min-w-0 flex-col items-start px-3 py-3.5 text-left">
        <span className="max-w-full truncate type-footnote font-semibold text-muted-foreground">{label}</span>
        <span className={cn("mt-2 max-w-full truncate type-figure tabular-nums", wide ? "text-[32px]" : "text-[24px]")}>{value}</span>
        <span className="mt-0.5 max-w-full truncate type-footnote text-muted-foreground">{unit}</span>
        <span aria-hidden="true" className="mt-3 block h-[2px] w-full bg-border"><span className="block h-full bg-primary" style={{ width: `${progress * 100}%` }} /></span>
      </Tile>
    );
  };
  return (
    <div className={cn("mx-auto flex w-full flex-col gap-5 pb-4", wide && "max-w-[680px]")}>
      <header>
        <p className="type-kicker text-muted-foreground">{date}</p>
        <Title className={cn("mt-1 truncate text-[32px] font-bold leading-[1.1] tracking-[-0.025em] text-foreground", wide && "text-[40px]")}>{name ? `Hola, ${name}` : "Hola, Nicolás"}</Title>
      </header>

      {/* La semana como en la app: el día de hoy en una tesela dorada plana, como el icono. */}
      <ol aria-hidden="true" className="grid grid-cols-7 gap-1">
        {demoWeek().map((day) => (
          <li key={day.letter} className={cn("flex h-16 min-w-0 flex-col items-center justify-center gap-[3px] rounded-[16px]", day.isToday ? "gold-glass text-foreground" : "text-foreground")}>
            <span className={cn("text-[11px] font-semibold", day.isToday ? "text-foreground/75" : "text-muted-foreground")}>{day.letter}</span>
            <span className="font-figure text-[18px] font-bold leading-none tabular-nums">{day.day}</span>
            <span className={cn("h-1 w-1 rounded-full", day.trained ? (day.isToday ? "bg-foreground" : "bg-primary") : "bg-transparent")} />
          </li>
        ))}
      </ol>

      {onSession
        ? <button type="button" onClick={onSession} aria-label={`Empezar ${DEMO_SESSION.title}`} className={cn(cardClass, "transition-transform duration-150 active:scale-[0.99] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring")}>{card}</button>
        : <div className={cardClass}>{card}</div>}

      <div className="grid grid-cols-3 gap-2">
        {figure("Calorías", (2300).toLocaleString("es-ES"), "kcal al día", 0.4, onNutrition)}
        {figure("Proteína", "150", "g al día", 0.4, onNutrition)}
        {figure("Sesiones", `${done}/${DEMO_ROUTINE.length}`, "esta semana", done / DEMO_ROUTINE.length, onSession)}
      </div>
    </div>
  );
}

/**
 * Captura REAL de la app dentro del marco del teléfono. La imagen trae su propia barra de
 * estado (por eso `chrome={false}`); si aún no está el fichero, se pinta `fallback`.
 */
export function PhoneShot({ src, alt, className, fallback }: { src: string; alt: string; className?: string; fallback?: ReactNode }) {
  const [failed, setFailed] = useState(false);
  if (failed && fallback) return <>{fallback}</>;
  return (
    <PhoneFrame className={className} screenClassName="bg-background" chrome={false}>
      {!failed && (
        <img
          src={src}
          alt={alt}
          className="h-full w-full object-cover object-top"
          loading="lazy"
          decoding="async"
          onError={() => setFailed(true)}
        />
      )}
    </PhoneFrame>
  );
}
