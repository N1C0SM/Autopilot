import { achievementBadge, type HabitAchievement } from "@/shared/lib/habit";
import { cn } from "@/shared/lib/utils";

/** El tamaño de la cifra para que siempre quepa dentro del círculo. */
const fit = (text: string, big: number) => (text.length <= 2 ? big : text.length <= 4 ? big * 0.8 : text.length <= 6 ? big * 0.58 : big * 0.42);

/** Medalla con su cinta: la de tu último logro; si aún no hay, la que tienes más cerca, apagada y con su avance (`MedalArt` en la app). */
export const MedalArt = ({ item, progress, className }: { item: HabitAchievement; progress: number; className?: string }) => {
  const done = progress >= 1;
  const text = achievementBadge(item);
  return (
    <svg viewBox="0 0 96 96" aria-hidden="true" className={className}>
      <path d="M22 2H41L57 34L41 42Z" fill="#8b8370" />
      <path d="M74 2H55L39 34L55 42Z" fill="#a89f8a" />
      <circle cx="48" cy="61" r="33" className={done ? "fill-[hsl(var(--brand))]" : "fill-secondary"} />
      <circle cx="48" cy="61" r="27.5" fill="none" strokeWidth="1.5" className={done ? "stroke-black/25" : "stroke-foreground/10"} />
      {!done && progress > 0 && (
        <circle cx="48" cy="61" r="31.5" fill="none" strokeWidth="3" strokeLinecap="round" pathLength={1} strokeDasharray={`${progress} 1`}
          transform="rotate(-90 48 61)" className="stroke-[hsl(var(--brand))]" />
      )}
      <text x="48" y="61" textAnchor="middle" dominantBaseline="central" fontWeight="700" fontSize={fit(text, 26)} className={cn(done ? "fill-[#171611]" : "fill-muted-foreground")}>{text}</text>
    </svg>
  );
};

/** Un disco de gimnasio con tu mejor marca grabada (`PlateArt` en la app). */
export const PlateArt = ({ value, unit, className }: { value: string; unit: string; className?: string }) => (
  <svg viewBox="0 0 96 96" aria-hidden="true" className={className}>
    <circle cx="48" cy="48" r="46" fill="#45423a" />
    <circle cx="48" cy="48" r="42" fill="#35322c" />
    <circle cx="48" cy="48" r="42" fill="none" stroke="#5b574c" strokeWidth="1" />
    {[45, 135, 225, 315].map((angle) => (
      <path key={angle} d="M38 12.5A37 37 0 0 1 58 12.5" transform={`rotate(${angle} 48 48)`} fill="none" stroke="#1b1a16" strokeWidth="5" strokeLinecap="round" />
    ))}
    <circle cx="48" cy="48" r="28" fill="#26241f" stroke="#5b574c" strokeWidth="1" />
    <text x="48" y="45" textAnchor="middle" dominantBaseline="central" fontWeight="700" fontSize={fit(value, 25)} fill="#f5f0e8">{value}</text>
    <text x="48" y="62" textAnchor="middle" dominantBaseline="central" fontWeight="600" fontSize="10" fill="#aab776">{unit}</text>
  </svg>
);
