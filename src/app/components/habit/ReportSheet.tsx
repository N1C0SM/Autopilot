import { useState } from "react";
import { toast } from "sonner";
import ResponsiveSheet from "@/app/components/dashboard/ResponsiveSheet";
import { Button } from "@/shared/components/ui/button";
import { Switch } from "@/shared/components/ui/switch";
import { Textarea } from "@/shared/components/ui/textarea";
import { REPORT_REASONS, type ReportReason } from "@/shared/lib/feedback";
import { hapticNotify, hapticSelection } from "@/shared/lib/native";
import { blockUser, reportAbuse, SAFETY_COPY } from "@/shared/lib/safety";
import { cn } from "@/shared/lib/utils";

/** A quién se denuncia: una persona, un grupo o una persona dentro de un grupo. */
export interface ReportTarget { name: string; user?: string; group?: string; /** El mensaje del chat. */ chat?: string }

function ReportForm({ target, onDone }: { target: ReportTarget; onDone: (blocked: boolean) => void }) {
  const [reason, setReason] = useState<ReportReason | null>(null);
  const [text, setText] = useState("");
  const [block, setBlock] = useState(true);
  const [busy, setBusy] = useState(false);
  const send = async () => {
    if (!reason || busy) return;
    setBusy(true);
    const sent = await reportAbuse(reason, text, target);
    if (!sent) { setBusy(false); void hapticNotify("error"); toast.error(SAFETY_COPY.failed); return; }
    const blocked = Boolean(target.user && block) && await blockUser(target.user as string);
    void hapticNotify("success");
    toast.success(SAFETY_COPY.sent);
    onDone(blocked);
  };
  return (
    <form className="flex min-h-0 flex-col gap-4 overflow-y-auto pb-6" onSubmit={(event) => { event.preventDefault(); void send(); }}>
      <p className="type-subhead text-muted-foreground">{SAFETY_COPY.detail}</p>
      <div role="group" aria-label={SAFETY_COPY.ask} className="flex flex-wrap gap-2">
        {REPORT_REASONS.map(({ id, title }) => (
          <button key={id} type="button" aria-pressed={reason === id} onClick={() => { void hapticSelection(); setReason(id); }}
            className={cn("min-h-11 rounded-[14px] px-4 type-subhead font-semibold transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring", reason === id ? "bg-foreground text-background" : "bg-secondary")}>{title}</button>
        ))}
      </div>
      <Textarea aria-label={SAFETY_COPY.placeholder} value={text} maxLength={600} rows={3} placeholder={SAFETY_COPY.placeholder} onChange={(event) => setText(event.target.value)} />
      {target.user && (
        <label className="flex items-center gap-3">
          <span className="min-w-0 flex-1"><span className="block type-body">{SAFETY_COPY.also}</span><span className="block type-footnote text-muted-foreground">{SAFETY_COPY.alsoHint}</span></span>
          <Switch checked={block} onCheckedChange={(on) => { void hapticSelection(); setBlock(on); }} aria-label={SAFETY_COPY.also} />
        </label>
      )}
      <Button type="submit" size="lg" className="w-full shrink-0" disabled={!reason || busy}>{busy ? "Enviando…" : "Enviar"}</Button>
    </form>
  );
}

/** Denunciar a alguien o a un grupo (`ReportSheet` en la app). */
export default function ReportSheet({ target, onClose, onBlocked }: { target: ReportTarget | null; onClose: () => void; onBlocked?: () => void }) {
  return (
    <ResponsiveSheet open={target !== null} onOpenChange={(open) => { if (!open) onClose(); }} title={target ? `Denunciar a ${target.name}` : ""}>
      {target && <ReportForm target={target} onDone={(blocked) => { onClose(); if (blocked) onBlocked?.(); }} />}
    </ResponsiveSheet>
  );
}

/** Pregunta y bloquea; verdadero si ya está hecho. */
export async function askToBlock(id: string, name: string): Promise<boolean> {
  if (!window.confirm(SAFETY_COPY.blockAsk(name))) return false;
  const done = await blockUser(id);
  void hapticNotify(done ? "success" : "error");
  if (done) toast.success(SAFETY_COPY.blocked(name)); else toast.error(SAFETY_COPY.failed);
  return done;
}
