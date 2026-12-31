import { useEffect, useMemo, useState } from "react";
import { ChevronDown, Share } from "lucide-react";
import ResponsiveSheet from "@/app/components/dashboard/ResponsiveSheet";
import { Button } from "@/shared/components/ui/button";
import { SegmentThumb } from "@/shared/components/ui/tabs";
import { WorkoutStoryShare } from "@/app/components/dashboard/WorkoutStoryShare";
import { FriendFace } from "@/app/components/habit/Friends";
import { RankBadge, RankBody } from "@/app/components/habit/FriendVersus";
import type { FriendGroup } from "@/shared/lib/friendGroups";
import { groupMuscles, groupMusclesLine, groupSides, loadGroupMuscles } from "@/shared/lib/groupMuscles";
import { overallRank, RANK_COLORS, RANK_NAMES, type MuscleRanks } from "@/shared/lib/muscleRanks";
import { hapticSelection } from "@/shared/lib/native";
import { cn } from "@/shared/lib/utils";

/** Todo el grupo, músculo a músculo: la silueta de cada uno, quién manda y, al tocar, la clasificación (`GroupMusclesCard` en la app). */
export default function GroupMuscles({ group }: { group: FriendGroup }) {
  const [levels, setLevels] = useState<Record<string, MuscleRanks> | null>(null);
  const [side, setSide] = useState<"front" | "back">("front");
  const [open, setOpen] = useState<string | null>(null);
  const [sharing, setSharing] = useState(false);
  const sides = useMemo(() => (levels ? groupSides(group.people, levels) : []), [group.people, levels]);
  useEffect(() => { let active = true; void loadGroupMuscles(group.id).then((value) => { if (active) setLevels(value); }); return () => { active = false; }; }, [group.id, group.people.length]);
  const muscles = levels ? groupMuscles(group.people, levels) : [];
  if (!levels || group.people.length < 2 || !muscles.length) return null;
  const clean = (name: string) => name.replace("@", "");
  return (
    <section aria-label="Músculos del grupo" className="surface-card shrink-0 pb-1 pt-4 animate-in fade-in">
      <h3 className="px-4 type-title3">Músculos</h3>
      <p className="mt-1 px-4 type-subhead text-muted-foreground">{groupMusclesLine(muscles)}</p>
      <ul className="mt-4 flex gap-5 overflow-x-auto px-4 [scrollbar-width:none]">
        {group.people.map((p) => {
          const ranks = levels[p.user_id] ?? {}, level = overallRank(ranks);
          return (
            <li key={p.user_id} className="flex w-[104px] shrink-0 flex-col items-center">
              <RankBody ranks={ranks} side={side} className="h-[190px]" />
              <span className="mt-2 max-w-full truncate type-subhead font-semibold">{p.is_me ? "Tú" : p.name}</span>
              <span className="type-footnote text-muted-foreground">{level === null ? "Sin nivel" : RANK_NAMES[level]}</span>
            </li>
          );
        })}
      </ul>
      <div role="tablist" aria-label="Lado del cuerpo" className="relative mx-auto mb-2 mt-4 flex h-10 w-[220px] items-center gap-1 rounded-full bg-[hsl(var(--segment-track,var(--secondary)))] p-1">
        <SegmentThumb />
        {([["front", "Delante"], ["back", "Detrás"]] as const).map(([id, label]) => (
          <button key={id} type="button" role="tab" aria-selected={side === id} onClick={() => { void hapticSelection(); setSide(id); }}
            className={cn("relative h-full flex-1 rounded-full type-subhead", side === id ? "font-semibold text-foreground" : "text-muted-foreground")}>{label}</button>
        ))}
      </div>
      <div className="mb-4 mt-4 grid grid-cols-5 px-2">
        {RANK_NAMES.map((name, i) => <span key={name} className="flex flex-col items-center gap-1.5"><span aria-hidden="true" className="h-1.5 w-8 rounded-full" style={{ background: RANK_COLORS[i] }} /><span className="type-caption1 text-muted-foreground">{name}</span></span>)}
      </div>
      {sides.length > 0 && <div className="mb-4 px-4"><Button type="button" variant="secondary" size="lg" className="w-full" onClick={() => { void hapticSelection(); setSharing(true); }}><Share aria-hidden="true" />Compartir imagen</Button></div>}
      <ResponsiveSheet open={sharing} onOpenChange={setSharing} title={group.name}>
        <div className="min-h-0 overflow-y-auto pb-6"><WorkoutStoryShare title={group.name} volumeKg={0} sets={0} exercises={0} muscles={[]} group={sides} /></div>
      </ResponsiveSheet>
      <ul className="px-4">
        {muscles.map((muscle) => (
          <li key={muscle.name} className="sep-t">
            <button type="button" aria-expanded={open === muscle.name} onClick={() => { void hapticSelection(); setOpen(open === muscle.name ? null : muscle.name); }} className="flex min-h-[60px] w-full items-center gap-3 text-left active:opacity-60">
              <span className="min-w-0 flex-1">
                <span className="block type-body font-semibold">{muscle.name}</span>
                <span className={cn("block type-footnote", muscle.mine ? "font-semibold text-[hsl(var(--brand))]" : "text-muted-foreground")}>{muscle.text}</span>
              </span>
              <span aria-hidden="true" className="flex -space-x-2">{muscle.leaders.slice(0, 3).map((p) => <span key={p.user_id} className="rounded-full ring-2 ring-card"><FriendFace name={clean(p.name)} url={p.avatar_url} size={28} /></span>)}</span>
              <ChevronDown aria-hidden="true" strokeWidth={2.5} className={cn("h-4 w-4 shrink-0 text-muted-foreground/60 transition-transform motion-reduce:transition-none", open === muscle.name && "rotate-180")} />
            </button>
            {open === muscle.name && (
              <ol className="pb-3 animate-in fade-in">
                {muscle.rows.map(({ person, level, place }) => (
                  <li key={person.user_id} className="flex min-h-[44px] items-center gap-3">
                    <span className="w-5 text-center type-subhead font-semibold tabular-nums text-muted-foreground">{place}</span>
                    <FriendFace name={clean(person.name)} url={person.avatar_url} size={28} />
                    <span className={cn("min-w-0 flex-1 truncate type-subhead", person.is_me && "font-semibold")}>{person.is_me ? "Tú" : person.name}</span>
                    <span className="type-footnote text-muted-foreground">{RANK_NAMES[level]}</span>
                    <RankBadge level={level} size={56} />
                  </li>
                ))}
              </ol>
            )}
          </li>
        ))}
      </ul>
    </section>
  );
}
