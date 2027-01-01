import { useEffect, useState } from "react";
import { ChevronLeft } from "lucide-react";
import { toast } from "sonner";
import { SegmentThumb } from "@/shared/components/ui/tabs";
import { Spinner } from "@/shared/components/ui/spinner";
import { MuscleMapFigure } from "@/app/components/dashboard/MuscleMapFigure";
import { FriendFace, friendRanks, removeFriend, SocialPlusCard, type useFriends } from "@/app/components/habit/Friends";
import FriendShowcase from "@/app/components/habit/FriendShowcase";
import ReportSheet, { askToBlock } from "@/app/components/habit/ReportSheet";
import { Button } from "@/shared/components/ui/button";
import { SAFETY_COPY } from "@/shared/lib/safety";
import { hapticSelection } from "@/shared/lib/native";
import { overallRank, RANK_COLORS, RANK_NAMES, type MuscleRanks as Ranks } from "@/shared/lib/muscleRanks";
import { cn } from "@/shared/lib/utils";

/** El rango en cinco pasos: se ve de un vistazo dónde estás y cuánto queda (`RankBadge` en la app). */
export const RankBadge = ({ level, size = 36, toward = 0 }: { level: number; size?: number; /** Avance hacia el siguiente, 0–1: se llena el paso que toca. */ toward?: number }) => (
  <span aria-hidden="true" className="flex shrink-0 gap-[3px]" style={{ width: size }}>
    {RANK_COLORS.map((color, i) => <span key={color} className="h-1.5 flex-1 overflow-hidden rounded-full" style={{ background: i <= level ? RANK_COLORS[level] : "hsl(var(--foreground) / 0.14)" }}>{i === level + 1 && toward > 0 && <span className="block h-full rounded-full" style={{ width: `${Math.round(toward * 100)}%`, background: RANK_COLORS[level], opacity: 0.45 }} />}</span>)}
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

/** Tú y un amigo, frente a frente: se abre tocándolo en el ranking o en Músculos (`FriendVersus` en la app). */
export default function FriendVersus({ id, ranks, social, onBack }: { id: string; ranks: Ranks; social: ReturnType<typeof useFriends>; onBack: () => void }) {
  const friend = social.friends.find((item) => item.friend_id === id);
  const name = friend?.name ?? "Tu amigo", first = name.split(" ")[0], sharedWeeks = friend?.shared_weeks ?? 0;
  const [found, setFound] = useState<Ranks | null>(null);
  const [reporting, setReporting] = useState(false);
  // Compararse es de Plus: sin él, su cara, qué añade Plus y lo que enseña.
  const free = social.board?.plus === false;
  const [side, setSide] = useState<"front" | "back">("front");
  useEffect(() => { let active = true; void friendRanks(id).then((value) => { if (active) setFound(value); }); return () => { active = false; }; }, [id]);
  const face = (who: string | null) => social.faces.find((item) => (who ? item.friend_id === who : item.is_me))?.avatar_url;
  const remove = async () => {
    if (!window.confirm(`¿Quitar a ${name} de tus amigos?`)) return;
    if (await removeFriend(id)) { onBack(); void social.load(); } else toast.error("No se pudo quitar. Inténtalo de nuevo.");
  };
  const block = async () => { if (await askToBlock(id, name)) { onBack(); void social.load(); } };
  const together = sharedWeeks > 0 && <p className="mt-3 text-center type-subhead text-muted-foreground">Lleváis {sharedWeeks} {sharedWeeks === 1 ? "semana" : "semanas"} entrenando los dos</p>;
  // Solo los músculos que entrenáis los dos: lo que uno no entrena no es ganar.
  const theirs = found ?? {};
  const gap = (muscle: string) => ranks[muscle] - theirs[muscle];
  const both = Object.keys(ranks).filter((m) => m in theirs).sort((a, b) => gap(b) - gap(a) || a.localeCompare(b));
  const wins = both.filter((m) => gap(m) > 0).length;
  const losses = both.filter((m) => gap(m) < 0).length;
  const onlyMe = Object.keys(ranks).filter((m) => !(m in theirs)).sort();
  const onlyThem = Object.keys(theirs).filter((m) => !(m in ranks)).sort();
  return (
    <div>
      <button type="button" onClick={() => { void hapticSelection(); onBack(); }} className="-ml-1 mb-2 flex min-h-11 items-center gap-0.5 px-1 type-body active:opacity-60">
        <ChevronLeft className="h-5 w-5" strokeWidth={2.5} aria-hidden="true" />Volver
      </button>
      {free ? (
        <section aria-label={name} className="space-y-5">
          <div className="flex flex-col items-center gap-2"><FriendFace name={name} url={face(id)} size={84} /><h3 className="max-w-full truncate type-title2">{name}</h3>{together}</div>
          <SocialPlusCard where="versus" names={[name]} />
        </section>
      ) : found === null ? <div className="flex min-h-60 items-center justify-center"><Spinner /></div> : (
        <section aria-label={`Tú contra ${name}`}>
          <div className="flex items-center">
            <Side name="Tú" url={face(null)} ranks={ranks} />
            <div className="text-center" aria-label={`Ganas en ${wins} músculos y ${name} en ${losses}`}>
              <p className="text-[24px] font-extrabold leading-none text-[hsl(var(--brand))]">VS</p>
              <p className="mt-1 type-headline tabular-nums">{wins} – {losses}</p>
            </div>
            <Side name={name} url={face(id)} ranks={theirs} />
          </div>
          {together}
          {/* Una silueta por persona; el mando la gira. */}
          <div className="mt-4 flex justify-center gap-6"><RankBody ranks={ranks} side={side} className="h-[300px]" /><RankBody ranks={theirs} side={side} className="h-[300px]" /></div>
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
              {both.map((muscle, i) => {
                const by = gap(muscle), text = by === 0 ? "Empate" : `${by > 0 ? "Ganas" : `Gana ${first}`} por ${levels(Math.abs(by))}`;
                return (
                  <li key={muscle} aria-label={`${muscle}: ${text}. Tú, ${RANK_NAMES[ranks[muscle]]}; ${name}, ${RANK_NAMES[theirs[muscle]]}`} className={cn("grid min-h-[64px] grid-cols-[1fr_auto_1fr] items-center gap-2", i > 0 && "sep-t")}>
                    <Mark level={ranks[muscle]} />
                    <span className="text-center"><span className="block type-subhead font-semibold">{muscle}</span><span className={cn("block type-footnote", by > 0 ? "font-semibold text-[hsl(var(--brand))]" : "text-muted-foreground")}>{text}</span></span>
                    <Mark level={theirs[muscle]} right />
                  </li>
                );
              })}
            </ul>
          ) : Object.keys(theirs).length > 0 && <p className="mt-5 text-center type-subhead text-muted-foreground">Aún no habéis entrenado los mismos músculos.</p>}
          {Object.keys(theirs).length === 0 && <p className="mt-5 text-center type-subhead text-muted-foreground">{first} aún no tiene niveles. Los verás cuando entrene con Autopilot.</p>}
          {Object.keys(theirs).length > 0 && (onlyMe.length > 0 || onlyThem.length > 0) && (
            <p className="mt-3 px-1 type-footnote text-muted-foreground">
              {onlyMe.length > 0 && <span className="block">Solo tú: {onlyMe.join(", ").toLowerCase()}.</span>}
              {onlyThem.length > 0 && <span className="block">Solo {first}: {onlyThem.join(", ").toLowerCase()}.</span>}
            </p>
          )}
        </section>
      )}
      {found !== null && friend && <FriendShowcase id={id} name={first} />}
      {found !== null && (
        <div className="mt-6">
          <Button type="button" variant="ghost" size="lg" className="w-full" onClick={() => setReporting(true)}>{SAFETY_COPY.report}</Button>
          <Button type="button" variant="ghost" size="lg" className="w-full text-destructive" onClick={() => void block()}>{SAFETY_COPY.block}</Button>
          <Button type="button" variant="ghost" size="lg" className="w-full text-destructive" onClick={() => void remove()}>Quitar de amigos</Button>
        </div>
      )}
      <ReportSheet target={reporting ? { name, user: id } : null} onClose={() => setReporting(false)} onBlocked={() => { onBack(); void social.load(); }} />
    </div>
  );
}
