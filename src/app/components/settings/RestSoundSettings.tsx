import { useEffect, useRef, useState } from "react";
import { Check } from "lucide-react";
import { toast } from "sonner";
import { ListGroup } from "@/shared/components/ui/list";
import { Switch } from "@/shared/components/ui/switch";
import { hapticSelection } from "@/shared/lib/native";
import {
  getRestSound, getRestVibrate, importRestSound, ownRestSound, playRestSound, REST_COPY, REST_SOUNDS, setRestSound, setRestVibrate, stopRestSound, type RestSound,
} from "@/shared/lib/restAlarm";

/** Ajustes → Tu forma de entrenar: lo que suena y vibra al acabar el descanso (`restSoundSection` en la app). */
const RestSoundSettings = ({ className }: { className?: string }) => {
  const [sound, setSound] = useState<RestSound>(getRestSound);
  const [vibrate, setVibrate] = useState(getRestVibrate);
  const [own, setOwn] = useState(ownRestSound);
  const fileRef = useRef<HTMLInputElement>(null);
  useEffect(() => stopRestSound, []);

  const pick = (next: RestSound) => { void hapticSelection(); setSound(setRestSound(next)); void playRestSound(next); };
  const upload = async (file: File | undefined) => {
    if (!file) return;
    if (!(await importRestSound(file))) { toast.error(REST_COPY.failed); return; }
    setOwn(ownRestSound()); setSound("propio");
    void playRestSound("propio");
  };
  const row = (id: RestSound, title: string, onClick = () => pick(id)) => (
    <button key={id} type="button" aria-pressed={sound === id} onClick={onClick}
      className="flex min-h-[48px] w-full items-center gap-3 text-left type-body transition-opacity sep-b active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
      <span className="min-w-0 flex-1 truncate">{title}</span>
      {sound === id && <Check className="h-5 w-5 shrink-0 text-[hsl(var(--brand))]" strokeWidth={2.5} aria-hidden="true" />}
    </button>
  );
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
