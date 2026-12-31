import { useEffect, useState } from "react";
import ResponsiveSheet from "@/app/components/dashboard/ResponsiveSheet";
import { MedalArt } from "@/app/components/habit/ProgressArt";
import { Button } from "@/shared/components/ui/button";
import type { HabitAchievement } from "@/shared/lib/habit";
import { hapticNotify, hapticTap } from "@/shared/lib/native";
import { rewardLine, rewardOf, rewardPlace } from "@/shared/lib/rewards";
import { playRestSound, type RestSound } from "@/shared/lib/restAlarm";

const FLIP_AT = 900, TURN = 1100;
const still = () => window.matchMedia?.("(prefers-reduced-motion: reduce)").matches ?? false;

/** Una medalla recién ganada: sale, se da la vuelta y detrás está lo que has desbloqueado (`MedalReveal` en la app). */
function One({ item, last, onNext }: { item: HabitAchievement; last: boolean; onNext: () => void }) {
  const reward = rewardOf(item.id);
  const [turned, setTurned] = useState(false);
  const [told, setTold] = useState(false);
  useEffect(() => {
    void hapticNotify("success");
    if (!reward) return;
    const flip = setTimeout(() => setTurned(true), still() ? 0 : FLIP_AT);
    const tell = setTimeout(() => { setTold(true); void hapticTap(); }, still() ? 0 : FLIP_AT + TURN * 0.6);
    return () => { clearTimeout(flip); clearTimeout(tell); };
  }, [reward]);
  return (
    <div className="flex min-h-0 flex-1 flex-col items-center pb-6 text-center">
      <button type="button" disabled={!reward} aria-label={turned ? "Ver la medalla" : "Dar la vuelta a la medalla"} onClick={() => { void hapticTap(); setTurned(!turned); setTold(!turned); }} className="medal-stage my-auto pt-6">
        <span className="medal-in block">
          <span className={`medal-turn block h-[232px] w-[232px] ${turned ? "turned" : ""}`}>
            <span className="medal-face"><MedalArt item={item} progress={1} className="h-full w-full" /></span>
            {reward && <span className="medal-face back"><MedalArt item={item} progress={1} reward={reward} className="h-full w-full" /></span>}
          </span>
        </span>
      </button>
      <div key={told ? "premio" : "logro"} className="reveal-up flex min-h-[148px] w-full flex-col items-center" aria-live="polite">
        <p className="type-subhead text-muted-foreground">{told ? "Has desbloqueado" : item.badge ? "Reto conseguido" : "Logro conseguido"}</p>
        <p className="mt-1 type-title1">{told && reward ? reward.title : item.title}</p>
        <p className="mt-2 max-w-[30ch] type-body text-muted-foreground">{told && reward ? rewardPlace(reward) : item.detail}</p>
        {told && reward?.kind === "sound" && <Button type="button" variant="secondary" className="mt-4" onClick={() => void playRestSound(reward.id as RestSound)}>Oírlo</Button>}
        <span className="sr-only">{reward ? rewardLine(reward, true) : ""}</span>
      </div>
      <Button type="button" className="mt-5 h-12 w-full" onClick={onNext}>{last ? "Seguir" : "La siguiente"}</Button>
    </div>
  );
}

/** Una detrás de otra, si has ganado varias. */
export function MedalReveal({ items, onDone }: { items: HabitAchievement[]; onDone: () => void }) {
  const [index, setIndex] = useState(0);
  const item = items[index];
  useEffect(() => { if (!items.length) setIndex(0); }, [items.length]);
  return (
    <ResponsiveSheet open={!!item} onOpenChange={(open) => { if (!open) onDone(); }} title="Medalla" hideTitle desktopClassName="sm:max-w-md">
      {item && <One key={item.id} item={item} last={index === items.length - 1} onNext={() => { void hapticTap(); if (index === items.length - 1) onDone(); else setIndex(index + 1); }} />}
    </ResponsiveSheet>
  );
}
