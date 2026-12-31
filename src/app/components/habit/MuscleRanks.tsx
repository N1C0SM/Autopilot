import { useState } from "react";
import { UserPlus } from "lucide-react";
import { Button } from "@/shared/components/ui/button";
import { SegmentThumb } from "@/shared/components/ui/tabs";
import { ListGroup } from "@/shared/components/ui/list";
import { MuscleMapFigure } from "@/app/components/dashboard/MuscleMapFigure";
import { FriendFace, friendRanks, shareFriendCode, ShowMyFace, type useFriends } from "@/app/components/habit/Friends";
import { hapticSelection } from "@/shared/lib/native";
import { overallRank, RANK_COLORS, RANK_NAMES, type MuscleRanks as Ranks } from "@/shared/lib/muscleRanks";
import { cn } from "@/shared/lib/utils";

/** El rango en cinco pasos: se ve de un vistazo dónde estás y cuánto queda (`RankBadge` en la app). */
export const RankBadge = ({ level, size = 36 }: { level: number; size?: number }) => (
  <span aria-hidden="true" className="flex shrink-0 gap-[3px]" style={{ width: size }}>
    {RANK_COLORS.map((color, i) => <span key={color} className="h-1.5 flex-1 rounded-full" style={{ background: i <= level ? RANK_COLORS[level] : "hsl(var(--foreground) / 0.14)" }} />)}
  </span>
);

/** La silueta con cada músculo del color de su nivel; en una zona compartida manda el mejor. */
export const RankBody = ({ ranks, side, className }: { ranks: Ranks; side: "front" | "back"; className?: string }) => (
  <span aria-hidden="true" className={cn("flex [&_svg]:h-full [&_svg]:w-auto", className)}>
    <MuscleMapFigure side={side} muscles={Object.keys(ranks).sort((a, b) => ranks[b] - ranks[a])} intensityFor={(muscle) => RANK_COLORS[ranks[muscle] ?? 0]} />
  </span>
);

const Side = ({ name, url, ranks }: { name: string; url?: string | null; ranks: Ranks }) => {
  const level = overallRank(ranks);
  return (
    <div className="flex min-w-0 flex-1 flex-col items-center gap-1.5">
      <FriendFace name={name} url={url} size={76} ring={level === null ? "hsl(var(--border))" : RANK_COLORS[level]} />
      <span className="max-w-full truncate type-headline">{name}</span>
      <span className="type-footnote font-semibold text-muted-foreground">{level === null ? "Sin nivel" : RANK_NAMES[level]}</span>
    </div>
  );
};

const levels = (n: number) => `${n} ${n === 1 ? "nivel" : "niveles"}`;
/** El nivel de un lado de la comparación. */
const Mark = ({ level, right }: { level: number; right?: boolean }) => (
  <span aria-hidden="true" className={cn("flex items-center gap-2 type-footnote text-muted-foreground", right && "flex-row-reverse")}><span className="h-2.5 w-2.5 shrink-0 rounded-full" style={{ background: RANK_COLORS[level] }} />{RANK_NAMES[level]}</span>
);

/** «Músculos»: tu silueta por niveles, qué tienes mejor y tú contra un amigo (`MuscleRanksView` en la app). */
export default function MuscleRanks({ ranks, social }: { ranks: Ranks; social: ReturnType<typeof useFriends> }) {
  const [rival, setRival] = useState<{ id: string; name: string; ranks: Ranks } | null>(null);
  const [loading, setLoading] = useState(false);
  const [side, setSide] = useState<"front" | "back">("front");
  const level = overallRank(ranks);
  const sorted = Object.entries(ranks).sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]));
  const faceOf = (id: string) => social.faces.find((face) => face.friend_id === id)?.avatar_url;
  const mine = social.faces.find((face) => face.is_me)?.avatar_url;
  // Solo los músculos que entrenáis los dos: lo que uno no entrena no es ganar.
  const theirs = rival?.ranks ?? {};
  const gap = (muscle: string) => ranks[muscle] - theirs[muscle];
  const both = Object.keys(ranks).filter((m) => m in theirs).sort((a, b) => gap(b) - gap(a) || a.localeCompare(b));
  const wins = both.filter((m) => gap(m) > 0).length;
  const losses = both.filter((m) => gap(m) < 0).length;
  const onlyMe = Object.keys(ranks).filter((m) => !(m in theirs)).sort();
  const onlyThem = Object.keys(theirs).filter((m) => !(m in ranks)).sort();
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
            <Side name="Tú" url={mine} ranks={ranks} />
            <div className="text-center" aria-label={`Ganas en ${wins} músculos y ${rival.name} en ${losses}`}>
              <p className="text-[24px] font-extrabold leading-none text-[hsl(var(--brand))]">VS</p>
              <p className="mt-1 type-headline tabular-nums">{wins} – {losses}</p>
            </div>
            <Side name={rival.name} url={faceOf(rival.id)} ranks={rival.ranks} />
          </div>
          {/* Una silueta por persona; el mando la gira. */}
          <div className="mt-4 flex justify-center gap-6"><RankBody ranks={ranks} side={side} className="h-[300px]" /><RankBody ranks={rival.ranks} side={side} className="h-[300px]" /></div>
          <div role="tablist" aria-label="Lado del cuerpo" className="relative mx-auto mt-4 flex h-10 w-[220px] items-center gap-1 rounded-full bg-[hsl(var(--segment-track,var(--secondary)))] p-1">
            <SegmentThumb />
            {([["front", "Delante"], ["back", "Detrás"]] as const).map(([id, label]) => (
              <button key={id} type="button" role="tab" aria-selected={side === id} onClick={() => { void hapticSelection(); setSide(id); }}
                className={cn("relative h-full flex-1 rounded-full type-subhead", side === id ? "font-semibold text-foreground" : "text-muted-foreground")}>{label}</button>
            ))}
          </div>
          {/* Músculo a músculo: quién gana y por cuánto; tu nivel a la izquierda y el suyo a la derecha. */}
          {both.length > 0 ? (
            <ul className="surface-card mt-5 px-4">
              {both.map((name, i) => {
                const by = gap(name), text = by === 0 ? "Empate" : `${by > 0 ? "Ganas" : `Gana ${rival.name.split(" ")[0]}`} por ${levels(Math.abs(by))}`;
                return (
                  <li key={name} aria-label={`${name}: ${text}. Tú, ${RANK_NAMES[ranks[name]]}; ${rival.name}, ${RANK_NAMES[theirs[name]]}`} className={cn("grid min-h-[64px] grid-cols-[1fr_auto_1fr] items-center gap-2", i > 0 && "sep-t")}>
                    <Mark level={ranks[name]} />
                    <span className="text-center"><span className="block type-subhead font-semibold">{name}</span><span className={cn("block type-footnote", by > 0 ? "font-semibold text-[hsl(var(--brand))]" : "text-muted-foreground")}>{text}</span></span>
                    <Mark level={theirs[name]} right />
                  </li>
                );
              })}
            </ul>
          ) : Object.keys(theirs).length > 0 && <p className="mt-5 text-center type-subhead text-muted-foreground">Aún no habéis entrenado los mismos músculos.</p>}
          {Object.keys(theirs).length > 0 && (onlyMe.length > 0 || onlyThem.length > 0) && (
            <p className="mt-3 px-1 type-footnote text-muted-foreground">
              {onlyMe.length > 0 && <span className="block">Solo tú: {onlyMe.join(", ").toLowerCase()}.</span>}
              {onlyThem.length > 0 && <span className="block">Solo {rival.name.split(" ")[0]}: {onlyThem.join(", ").toLowerCase()}.</span>}
            </p>
          )}
        </section>
      ) : (
        <section aria-label="Tu nivel por músculo">
          {level === null
            ? <p className="type-subhead text-muted-foreground">Haz tu primer entreno y verás aquí el nivel de cada músculo.</p>
            : (
              <div>
                <p className="type-large-title leading-none">{RANK_NAMES[level]}</p>
                {sorted[0] && <p className="mb-3 mt-1.5 type-subhead text-muted-foreground">Lo mejor, {sorted[0][0].toLowerCase()}</p>}
                <RankBadge level={level} size={132} />
              </div>
            )}
          <div className="mt-5 flex justify-center gap-5"><RankBody ranks={ranks} side="front" className="h-[290px]" /><RankBody ranks={ranks} side="back" className="h-[290px]" /></div>
        </section>
      )}
      <div aria-hidden="true" className="surface-card grid grid-cols-5 py-3.5">
        {RANK_NAMES.map((name, i) => <span key={name} className="flex flex-col items-center gap-1.5"><span className="h-1.5 w-8 rounded-full" style={{ background: RANK_COLORS[i] }} /><span className="type-caption1 text-muted-foreground">{name}</span></span>)}
      </div>
      <p className="!mt-2.5 px-1 type-footnote text-muted-foreground">Tu nivel sube con lo que mejoras desde tu primera marca, no con los kilos que mueves. Sin kilos, cuentan las repeticiones.</p>
      {social.code && (
        <section aria-label="Compárate con un amigo">
          <h3 className="mb-3 type-title3">Compárate</h3>
          {social.friends.length === 0
            ? <Button type="button" variant="secondary" size="lg" className="w-full" onClick={() => void shareFriendCode(social.code as string)}><UserPlus className="h-4 w-4" aria-hidden="true" /> Invitar a un amigo</Button>
            : (
              <div className="flex gap-2.5 overflow-x-auto">
                {social.friends.map((friend) => (
                  <button key={friend.friend_id} type="button" disabled={loading} aria-pressed={rival?.id === friend.friend_id} onClick={() => void pick(friend.friend_id, friend.name)}
                    className={cn("flex min-h-12 shrink-0 items-center gap-2 rounded-full pl-1.5 pr-4 type-subhead font-semibold", rival?.id === friend.friend_id ? "bg-foreground text-background" : "bg-secondary")}><FriendFace name={friend.name} url={faceOf(friend.friend_id)} />{friend.name}</button>
                ))}
              </div>
            )}
          {rival && Object.keys(rival.ranks).length === 0 && <p className="mt-3 type-footnote text-muted-foreground">Tu amigo aún no tiene niveles. Los verás cuando abra Autopilot.</p>}
          <div className="mt-3 empty:hidden"><ShowMyFace faces={social.faces} hasFriends={social.friends.length > 0} onDone={() => void social.load()} /></div>
        </section>
      )}
      {!rival && sorted.length > 0 && (
        <ListGroup>
          {sorted.map(([name, rank], i) => (
            <div key={name} className={cn("flex min-h-[52px] items-center gap-3", i > 0 && "sep-t")}>
              <span className="flex-1 type-body">{name}</span>
              <span className="type-subhead text-muted-foreground">{RANK_NAMES[rank]}</span><RankBadge level={rank} size={44} />
            </div>
          ))}
        </ListGroup>
      )}
    </div>
  );
}
