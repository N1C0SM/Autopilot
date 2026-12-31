import { achievementBadge, type HabitAchievement } from "@/shared/lib/habit";
import { rewardImage } from "@/shared/lib/iconArt";
import type { Reward } from "@/shared/lib/rewards";
import { cn } from "@/shared/lib/utils";

/** El tamaño de la cifra para que siempre quepa dentro del círculo. */
const fit = (text: string, big: number) => (text.length <= 2 ? big : text.length <= 4 ? big * 0.8 : text.length <= 6 ? big * 0.58 : big * 0.42);

/** Medalla con su cinta: la de tu último logro; si aún no hay, la que tienes más cerca, apagada y con su avance (`MedalArt` en la app). */
export const MedalArt = ({ item, progress, className, reward }: { item: HabitAchievement; progress: number; className?: string; /** El reverso: lo que se gana, en vez de la cifra. */ reward?: Reward }) => {
  const done = progress >= 1, image = reward && rewardImage(reward), size = reward?.kind === "face" ? 48 : 36;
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
      {image && <foreignObject x={48 - size / 2} y={61 - size / 2} width={size} height={size}><img src={image} alt="" className="h-full w-full object-cover" style={{ borderRadius: reward?.kind === "face" ? "50%" : "22.4%" }} /></foreignObject>}
      {/* Un sonido, sus ondas; una tarjeta, su silueta. */}
      {reward?.kind === "sound" && <path d="M36 56v10M42 51v20M48 45v32M54 51v20M60 56v10" stroke="#171611" strokeWidth="3.6" strokeLinecap="round" />}
      {reward?.kind === "card" && <path d="M38.5 45.5h19a3 3 0 0 1 3 3v25a3 3 0 0 1-3 3h-19a3 3 0 0 1-3-3v-25a3 3 0 0 1 3-3ZM42 69v-5M48 69V57M54 69v-9" fill="none" stroke="#171611" strokeWidth="3" strokeLinecap="round" strokeLinejoin="round" />}
      {!reward && <text x="48" y="61" textAnchor="middle" dominantBaseline="central" fontWeight="700" fontSize={fit(text, 26)} className={cn(done ? "fill-[#171611]" : "fill-muted-foreground")}>{text}</text>}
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
