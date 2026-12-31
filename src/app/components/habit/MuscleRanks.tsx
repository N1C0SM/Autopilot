import { useState } from "react";
import { UserPlus } from "lucide-react";
import { Button } from "@/shared/components/ui/button";
import { ListGroup } from "@/shared/components/ui/list";
import { FriendRow, shareFriendCode, ShowMyFace, type useFriends } from "@/app/components/habit/Friends";
import FriendVersus, { RankBadge, RankBody } from "@/app/components/habit/FriendVersus";
import { overallRank, RANK_COLORS, RANK_NAMES, type MuscleRanks as Ranks, type MuscleStep } from "@/shared/lib/muscleRanks";
import { cn } from "@/shared/lib/utils";

export { RankBadge, RankBody };

/** «Músculos»: tu silueta por niveles, qué falta en cada uno y tus amigos para compararte (`MuscleRanksView` en la app). */
export default function MuscleRanks({ ranks, steps = {}, social }: { ranks: Ranks; steps?: Record<string, MuscleStep>; social: ReturnType<typeof useFriends> }) {
  const [rival, setRival] = useState<string | null>(null);
  const level = overallRank(ranks);
  // De más a menos nivel y, a igualdad, el que antes sube.
  const sorted = Object.entries(ranks).sort((a, b) => b[1] - a[1] || (steps[b[0]]?.progress ?? 0) - (steps[a[0]]?.progress ?? 0) || a[0].localeCompare(b[0]));
  if (rival) return <FriendVersus id={rival} ranks={ranks} social={social} onBack={() => setRival(null)} />;
  return (
    <div className="space-y-6">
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
      <div aria-hidden="true" className="surface-card grid grid-cols-5 py-3.5">
        {RANK_NAMES.map((name, i) => <span key={name} className="flex flex-col items-center gap-1.5"><span className="h-1.5 w-8 rounded-full" style={{ background: RANK_COLORS[i] }} /><span className="type-caption1 text-muted-foreground">{name}</span></span>)}
      </div>
      {social.code && (
        <section aria-label="Compárate con un amigo">
          <h3 className="mb-3 type-title3">Compárate</h3>
          {social.friends.length === 0
            ? <Button type="button" variant="secondary" size="lg" className="w-full" onClick={() => void shareFriendCode(social.code as string)}><UserPlus className="h-4 w-4" aria-hidden="true" /> Invitar a un amigo</Button>
            : (
              <ul className="surface-card px-4">
                {social.friends.map((friend, i) => (
                  <li key={friend.friend_id} className={cn(i > 0 && "sep-t")}>
                    <FriendRow name={friend.name} url={social.faces.find((face) => face.friend_id === friend.friend_id)?.avatar_url} onOpen={() => setRival(friend.friend_id)} />
                  </li>
                ))}
              </ul>
            )}
          <div className="mt-3 empty:hidden"><ShowMyFace faces={social.faces} hasFriends={social.friends.length > 0} onDone={() => void social.load()} /></div>
        </section>
      )}
      {sorted.length > 0 && (
        <section aria-label="Músculo a músculo">
          <h3 className="mb-3 type-title3">Músculo a músculo</h3>
          <ListGroup>
            {sorted.map(([name, rank], i) => (
              <div key={name} className={cn("flex min-h-[64px] items-center gap-3 py-2.5", i > 0 && "sep-t")}>
                <span className="min-w-0 flex-1">
                  <span className="block type-body">{name}</span>
                  {steps[name] && <span className="block type-footnote text-muted-foreground">{steps[name].text}</span>}
                </span>
                <span className="flex shrink-0 flex-col items-end gap-1.5"><span className="type-subhead text-muted-foreground">{RANK_NAMES[rank]}</span><RankBadge level={rank} size={64} toward={steps[name]?.progress} /></span>
              </div>
            ))}
          </ListGroup>
          <p className="mt-2.5 px-1 type-footnote text-muted-foreground">Tu nivel sube con lo que mejoras desde tu primera marca. Los kilos son los que podrías levantar una vez; sin kilos, cuentan las repeticiones.</p>
        </section>
      )}
    </div>
  );
}
