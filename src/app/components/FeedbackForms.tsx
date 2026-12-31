import { useState } from "react";
import { toast } from "sonner";
import Mascot from "@/app/components/dashboard/Mascot";
import ResponsiveSheet from "@/app/components/dashboard/ResponsiveSheet";
import { Button } from "@/shared/components/ui/button";
import { Textarea } from "@/shared/components/ui/textarea";
import { CANCEL_COPY, CANCEL_REASONS, FEEDBACK_COPY, FEEDBACK_KINDS, sendFeedback, type FeedbackKind } from "@/shared/lib/feedback";
import { hapticNotify, hapticSelection, hapticTap } from "@/shared/lib/native";
import { cn } from "@/shared/lib/utils";

/** Elegir uno de unos pocos: el elegido, en tinta. */
const Choice = ({ on, title, onClick }: { on: boolean; title: string; onClick: () => void }) => (
  <button type="button" aria-pressed={on} onClick={() => { void hapticSelection(); onClick(); }}
    className={cn("min-h-11 rounded-[14px] px-4 type-subhead font-semibold transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring", on ? "bg-foreground text-background" : "bg-secondary")}>{title}</button>
);

/** Ajustes → Sugerencias (`feedbackSection` en la app). */
export function FeedbackForm() {
  const [kind, setKind] = useState<FeedbackKind>("idea");
  const [text, setText] = useState("");
  const [state, setState] = useState<"idle" | "sending" | "sent">("idle");
  const send = async () => {
    setState("sending");
    const ok = await sendFeedback(kind, text);
    void hapticNotify(ok ? "success" : "error");
    if (ok) setText(""); else toast.error(FEEDBACK_COPY.failed);
    setState(ok ? "sent" : "idle");
  };
  return (
    <div className="space-y-4">
      <div className="px-4">
        <h3 className="type-title3">{FEEDBACK_COPY.title}</h3>
        <p className="mt-1 type-subhead text-muted-foreground">{FEEDBACK_COPY.detail}</p>
      </div>
      <div className="surface-card space-y-4 p-4">
        <div role="group" aria-label="De qué va" className="flex flex-wrap gap-2">
          {FEEDBACK_KINDS.map(({ id, title }) => <Choice key={id} title={title} on={kind === id} onClick={() => setKind(id)} />)}
        </div>
        <Textarea aria-label="Tu sugerencia" value={text} maxLength={1000} rows={5} placeholder={FEEDBACK_COPY.placeholder} onChange={(e) => { setText(e.target.value); setState("idle"); }} />
        <Button size="lg" className="w-full" disabled={!text.trim() || state === "sending"} onClick={() => void send()}>{state === "sending" ? "Enviando…" : "Enviar"}</Button>
        {state === "sent" && <p role="status" className="text-center type-subhead text-muted-foreground">{FEEDBACK_COPY.thanks}</p>}
      </div>
    </div>
  );
}

/** Al cancelar Plus (`CancelPlusSheet` en la app): se despide y pregunta por qué, sin obligar a nada. */
export function CancelPlusSheet({ open, busy, onOpenChange, onCancel }: { open: boolean; busy: boolean; onOpenChange: (open: boolean) => void; onCancel: (reason: string | null, message: string) => void }) {
  const [reason, setReason] = useState<string | null>(null);
  const [text, setText] = useState("");
  return (
    <ResponsiveSheet open={open} onOpenChange={onOpenChange} title={CANCEL_COPY.title} footer={
      <div className="space-y-2">
        <Button size="lg" className="w-full" onClick={() => { void hapticTap(); onOpenChange(false); }}>{CANCEL_COPY.stay}</Button>
        <Button variant="destructive" size="lg" className="w-full" disabled={busy} onClick={() => onCancel(reason, text)}>{busy ? "Cancelando…" : CANCEL_COPY.leave}</Button>
      </div>
    }>
      <div className="min-h-0 space-y-4 overflow-y-auto pb-4">
        <div className="flex items-center gap-4">
          <Mascot name="pantera-alto" className="h-[96px] shrink-0" />
          <p className="type-subhead text-muted-foreground">{CANCEL_COPY.detail}</p>
        </div>
        <p className="type-headline">{CANCEL_COPY.ask}</p>
        <div role="group" aria-label="Motivo" className="flex flex-wrap gap-2">
          {CANCEL_REASONS.map(({ id, title }) => <Choice key={id} title={title} on={reason === id} onClick={() => setReason(reason === id ? null : id)} />)}
        </div>
        <Textarea aria-label={CANCEL_COPY.placeholder} value={text} maxLength={1000} rows={3} placeholder={CANCEL_COPY.placeholder} onChange={(e) => setText(e.target.value)} />
      </div>
    </ResponsiveSheet>
  );
}
