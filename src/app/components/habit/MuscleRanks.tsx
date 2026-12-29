import { useState } from "react";
import { Hexagon, Star, UserPlus } from "lucide-react";
import { Button } from "@/shared/components/ui/button";
import { ListGroup } from "@/shared/components/ui/list";
import { MuscleMapFigure } from "@/app/components/dashboard/MuscleMapFigure";
import { friendRanks, shareFriendCode, type useFriends } from "@/app/components/habit/Friends";
import { hapticSelection } from "@/shared/lib/native";
import { overallRank, RANK_COLORS, RANK_NAMES, type MuscleRanks as Ranks } from "@/shared/lib/muscleRanks";
import { cn } from "@/shared/lib/utils";

export const RankBadge = ({ level, size = 36 }: { level: number; size?: number }) => (
  <span aria-hidden="true" className="relative inline-flex shrink-0 items-center justify-center" style={{ width: size, height: size }}>
    <Hexagon className="absolute inset-0 h-full w-full" fill={RANK_COLORS[level]} stroke="none" />
    <Star className="relative" style={{ width: size * 0.4, height: size * 0.4 }} fill="#fff" stroke="none" />
  </span>
);

/** La silueta con cada músculo del color de su nivel; en una zona compartida manda el mejor. */
export const RankBody = ({ ranks, side, className }: { ranks: Ranks; side: "front" | "back"; className?: string }) => (
  <span aria-hidden="true" className={cn("flex [&_svg]:h-full [&_svg]:w-auto", className)}>
    <MuscleMapFigure side={side} muscles={Object.keys(ranks).sort((a, b) => ranks[b] - ranks[a])} intensityFor={(muscle) => RANK_COLORS[ranks[muscle] ?? 0]} />
  </span>
);

const Side = ({ name, ranks }: { name: string; ranks: Ranks }) => {
  const level = overallRank(ranks);
  return (
    <div className="flex min-w-0 flex-1 flex-col items-center gap-1.5">
      <span aria-hidden="true" className="flex h-16 w-16 items-center justify-center rounded-full border-[3px] bg-secondary type-title2" style={{ borderColor: level === null ? "hsl(var(--border))" : RANK_COLORS[level] }}>{name.slice(0, 1).toUpperCase()}</span>
      <span className="max-w-full truncate type-headline">{name}</span>
      <span className="type-footnote font-semibold text-muted-foreground">{level === null ? "Sin nivel" : RANK_NAMES[level]}</span>
    </div>
  );
};

/** «Músculos»: tu silueta por niveles, qué tienes mejor y tú contra un amigo (`MuscleRanksView` en la app). */
export default function MuscleRanks({ ranks, social }: { ranks: Ranks; social: ReturnType<typeof useFriends> }) {
  const [rival, setRival] = useState<{ id: string; name: string; ranks: Ranks } | null>(null);
  const [loading, setLoading] = useState(false);
  const level = overallRank(ranks);
  const sorted = Object.entries(ranks).sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]));
  const all = rival ? [...new Set([...Object.keys(ranks), ...Object.keys(rival.ranks)])] : [];
  const wins = all.filter((m) => (ranks[m] ?? -1) > (rival?.ranks[m] ?? -1)).length;
  const losses = all.filter((m) => (ranks[m] ?? -1) < (rival?.ranks[m] ?? -1)).length;
  const pick = async (id: string, name: string) => {
    void hapticSelection();
    if (rival?.id === id) { setRival(null); return; }
    setLoading(true);
    const found = await friendRanks(id);
    setLoading(false);
    setRival({ id, name, ranks: found });
  };
  return (
    <div className="space-y-6">
      {rival ? (
        <section aria-label={`Tú contra ${rival.name}`}>
          <div className="flex items-center">
            <Side name="Tú" ranks={ranks} />
            <div className="text-center" aria-label={`Ganas en ${wins} músculos y ${rival.name} en ${losses}`}>
              <p className="text-[24px] font-extrabold leading-none text-[hsl(var(--brand))]">VS</p>
              <p className="mt-1 type-headline tabular-nums">{wins} – {losses}</p>
            </div>
            <Side name={rival.name} ranks={rival.ranks} />
          </div>
          <div className="mt-4 flex justify-center gap-6"><RankBody ranks={ranks} side="front" className="h-[260px]" /><RankBody ranks={rival.ranks} side="front" className="h-[260px]" /></div>
          <div className="mt-3 flex justify-center gap-12"><RankBody ranks={ranks} side="back" className="h-[150px]" /><RankBody ranks={rival.ranks} side="back" className="h-[150px]" /></div>
        </section>
      ) : (
        <section aria-label="Tu nivel por músculo">
          {level === null
            ? <p className="type-subhead text-muted-foreground">Registra dos veces un ejercicio y verás aquí el nivel de cada músculo.</p>
            : (
              <div className="flex items-center gap-3.5">
                <RankBadge level={level} size={54} />
                <div>
                  <p className="type-footnote text-muted-foreground">Tu rango</p>
                  <p className="type-large-title leading-none">{RANK_NAMES[level]}</p>
                  {sorted[0] && <p className="mt-1 type-subhead text-muted-foreground">Lo mejor, {sorted[0][0].toLowerCase()}</p>}
                </div>
              </div>
            )}
          <div className="mt-5 flex justify-center gap-5"><RankBody ranks={ranks} side="front" className="h-[290px]" /><RankBody ranks={ranks} side="back" className="h-[290px]" /></div>
        </section>
      )}
      <div aria-hidden="true" className="surface-card grid grid-cols-5 py-3.5">
        {RANK_NAMES.map((name, i) => <span key={name} className="flex flex-col items-center gap-1.5"><RankBadge level={i} size={30} /><span className="type-caption1 text-muted-foreground">{name}</span></span>)}
      </div>
      {social.code && (
        <section aria-label="Compárate con un amigo">
          <h3 className="mb-3 type-title3">Compárate</h3>
          {social.friends.length === 0
            ? <Button type="button" variant="secondary" size="lg" className="w-full" onClick={() => void shareFriendCode(social.code as string)}><UserPlus className="h-4 w-4" aria-hidden="true" /> Invitar a un amigo</Button>
            : (
              <div className="flex gap-2.5 overflow-x-auto">
                {social.friends.map((friend) => (
                  <button key={friend.friend_id} type="button" disabled={loading} aria-pressed={rival?.id === friend.friend_id} onClick={() => void pick(friend.friend_id, friend.name)}
                    className={cn("min-h-11 shrink-0 rounded-full px-4 type-subhead font-semibold", rival?.id === friend.friend_id ? "bg-foreground text-background" : "bg-secondary")}>{friend.name}</button>
                ))}
              </div>
            )}
          {rival && Object.keys(rival.ranks).length === 0 && <p className="mt-3 type-footnote text-muted-foreground">Tu amigo aún no tiene niveles. Los verás cuando abra su Progreso.</p>}
        </section>
      )}
      {!rival && sorted.length > 0 && (
        <ListGroup footer="Tu nivel sube con lo que mejoras desde tu primera marca, no con los kilos que mueves.">
          {sorted.map(([name, rank], i) => (
            <div key={name} className={cn("flex min-h-[52px] items-center gap-3", i > 0 && "sep-t")}>
              <RankBadge level={rank} size={28} /><span className="flex-1 type-body">{name}</span>
              <span className="type-subhead text-muted-foreground">{RANK_NAMES[rank]}</span>
            </div>
          ))}
        </ListGroup>
      )}
    </div>
  );
}
