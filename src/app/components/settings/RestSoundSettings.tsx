import { useEffect, useRef, useState } from "react";
import { Check, Lock } from "lucide-react";
import { toast } from "sonner";
import { ListGroup } from "@/shared/components/ui/list";
import { Switch } from "@/shared/components/ui/switch";
import { useAuth } from "@/shared/contexts/AuthContext";
import { hapticSelection } from "@/shared/lib/native";
import { goalFor, ownedAchievements } from "@/shared/lib/rewards";
import {
  getRestSound, getRestVibrate, importRestSound, ownRestSound, playRestSound, REST_COPY, REST_SOUNDS, setRestSound, setRestVibrate, stopRestSound, type RestSound,
} from "@/shared/lib/restAlarm";

/** Ajustes → Tu forma de entrenar: lo que suena y vibra al acabar el descanso (`restSoundSection` en la app). */
const RestSoundSettings = ({ className }: { className?: string }) => {
  const [sound, setSound] = useState<RestSound>(getRestSound);
  const [vibrate, setVibrate] = useState(getRestVibrate);
  const [own, setOwn] = useState(ownRestSound);
  const { user } = useAuth();
  const [owned] = useState(() => (user ? ownedAchievements(user.id) : new Set<string>()));
  const fileRef = useRef<HTMLInputElement>(null);
  useEffect(() => stopRestSound, []);

  const pick = (next: RestSound) => { void hapticSelection(); setSound(setRestSound(next)); void playRestSound(next); };
  const upload = async (file: File | undefined) => {
    if (!file) return;
    if (!(await importRestSound(file))) { toast.error(REST_COPY.failed); return; }
    setOwn(ownRestSound()); setSound("propio");
    void playRestSound("propio");
  };
  const row = (id: RestSound, title: string) => {
    // Bloqueado: se oye, no se elige, y dice con qué logro se gana.
    const goal = goalFor("sound", id), locked = goal && sound !== id && !owned.has(goal.id);
    return (
    <button key={id} type="button" aria-pressed={sound === id} onClick={() => (locked ? void playRestSound(id) : pick(id))}
      className="flex min-h-[48px] w-full items-center gap-3 text-left type-body transition-opacity sep-b active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
      <span className={`min-w-0 flex-1 ${locked ? "py-2" : ""}`}><span className={`block truncate ${locked ? "text-muted-foreground" : ""}`}>{title}</span>{locked && <span className="block type-footnote text-muted-foreground">Se gana con «{goal.title}»</span>}</span>
      {locked && <Lock className="h-4 w-4 shrink-0 text-muted-foreground" aria-label="Bloqueado" />}
      {sound === id && <Check className="h-5 w-5 shrink-0 text-[hsl(var(--brand))]" strokeWidth={2.5} aria-hidden="true" />}
    </button>
    );
  };
  return (
    <ListGroup className={className} header={REST_COPY.header} footer={REST_COPY.footer}>
      <div role="group" aria-label={REST_COPY.header}>
        {row("ninguno", REST_COPY.none)}
        {REST_SOUNDS.map((item) => row(item.id, item.title))}
        {own && row("propio", own)}
      </div>
      <button type="button" onClick={() => fileRef.current?.click()} className="flex min-h-[48px] w-full items-center gap-3 text-left type-body transition-opacity sep-b active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
        <span className="flex-1">{REST_COPY.own}</span><span className="text-muted-foreground">{REST_COPY.choose}</span>
      </button>
      <input ref={fileRef} type="file" accept="audio/*" className="hidden" aria-label={REST_COPY.own} onChange={(event) => { void upload(event.target.files?.[0]); event.target.value = ""; }} />
      <label className="flex min-h-[52px] items-center gap-3 type-body">
        <span className="flex-1">{REST_COPY.vibrate}</span>
        <Switch aria-label="Vibrar" checked={vibrate} onCheckedChange={(on) => { void hapticSelection(); setVibrate(setRestVibrate(on)); }} />
      </label>
    </ListGroup>
  );
};

export default RestSoundSettings;
