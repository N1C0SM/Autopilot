import { useEffect, useRef, useState } from "react";
import { ArrowUp, CircleHelp } from "lucide-react";
import tortuga from "@/shared/assets/avatares/tortuga.jpg";
import pantera from "@/shared/assets/avatares/pantera.jpg";
import ResponsiveSheet from "@/app/components/dashboard/ResponsiveSheet";
import { Button } from "@/shared/components/ui/button";
import { findHelp, HELP_HELLO, HELP_UNKNOWN, type HelpStep } from "@/shared/lib/helpTopics";
import { ADMIN_HELLO, ADMIN_TOPICS, ADMIN_UNKNOWN, findAdminTopic } from "@/shared/lib/adminTopics";
import { TOUR_PAGES } from "@/shared/lib/plusWelcome";
import { supabase } from "@/shared/integrations/supabase/client";
import { hapticSelection, hapticTap } from "@/shared/lib/native";
import { cn } from "@/shared/lib/utils";

interface Props {
  hasPlus?: boolean;
  /** En Admin contesta la tortuga, con los números de la app, y abre la sección que toca. */
  onOpenSection?: (section: string) => void;
  /** Los pasos del recorrido que lo enseñan («*», entero). */
  onShow?: (steps: readonly HelpStep[]) => void;
}
interface Line { mine: boolean; text: string; section?: string; steps?: readonly HelpStep[] }

/** Lo que se puede enseñar en esta pantalla (hay pasos que solo existen en la app). */
const showable = (steps: readonly HelpStep[], hasPlus: boolean) =>
  steps.filter(({ title }) => title === "*" || TOUR_PAGES.some((page) => page.title === title && !(hasPlus ? page.plus : page.nutrition)));

/** Sin la función en el servidor no se vuelve a intentar hasta recargar: contesta al momento con lo que sabe. */
let reachable = true;
/** La respuesta de la IA, o nada si no llega a tiempo. */
async function askAi(question: string, lines: Line[], plus: boolean, admin: boolean): Promise<Line | null> {
  if (!reachable) return null;
  const history = lines.slice(admin ? -10 : -6).map((line) => ({ role: line.mine ? "user" : "assistant", content: line.text }));
  const late = new Promise<null>((resolve) => window.setTimeout(() => resolve(null), admin ? 45_000 : 15_000));
  const reply = await Promise.race([supabase.functions.invoke("help-chat", { body: admin ? { question, history, admin } : { question, history, plus } }).catch(() => null), late]);
  if (reply?.error && (reply.error.name === "FunctionsFetchError" || reply.error.context?.status === 404)) reachable = false;
  const answer = reply?.data?.answer, steps = reply?.data?.steps;
  return typeof answer === "string" && answer ? { mine: false, text: answer, section: reply?.data?.section ?? undefined, steps: Array.isArray(steps) ? steps : [] } : null;
}

/** La pantera, siempre a mano (`HelpChat` en la app): le escribes lo que quieras, te contesta sobre tu caso y te lo enseña sobre la pantalla. */
export default function HelpChat({ hasPlus = false, onShow, onOpenSection }: Props) {
  const admin = Boolean(onOpenSection), face = admin ? tortuga : pantera;
  const [open, setOpen] = useState(false);
  const [lines, setLines] = useState<Line[]>([]);
  const [thinking, setThinking] = useState(false);
  const [text, setText] = useState("");
  const end = useRef<HTMLDivElement>(null);
  useEffect(() => { end.current?.scrollIntoView?.({ block: "end", behavior: "smooth" }); }, [lines, thinking]);

  const ask = async () => {
    const said = text.trim();
    if (!said || thinking) return;
    void hapticTap();
    setText("");
    setLines((old) => [...old, { mine: true, text: said }]);
    setThinking(true);
    const topic = findHelp(said), place = admin ? findAdminTopic(said) : null;
    const known: Line = admin ? { mine: false, text: place ? `Eso está en ${place.title}. ${place.about}` : ADMIN_UNKNOWN, section: place?.section } : { mine: false, text: topic ? (!hasPlus && topic.free) || topic.answer : HELP_UNKNOWN, steps: topic?.steps.map((title) => ({ title })) };
    const reply = (await askAi(said, lines, hasPlus, admin)) ?? known;
    setThinking(false);
    setLines((old) => [...old, { ...reply, steps: showable(reply.steps ?? [], hasPlus) }]);
  };
  const bubble = "max-w-[84%] rounded-[20px] px-4 py-2.5 type-body animate-in fade-in slide-in-from-bottom-1 duration-300";

  return (
    <>
      <button
        type="button" data-tour={admin ? undefined : "help"} aria-label={admin ? "Preguntar a la IA" : "Preguntar a la pantera"} aria-haspopup="dialog"
        onClick={() => { void hapticSelection(); setOpen(true); }}
        className="flex h-11 w-11 shrink-0 items-center justify-center rounded-full text-foreground transition-opacity active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
      >
        <CircleHelp className="h-[22px] w-[22px]" strokeWidth={1.75} aria-hidden="true" />
      </button>
      <ResponsiveSheet
        open={open} onOpenChange={setOpen} title="Pregúntame" bar
        footer={
          <form className="flex items-center gap-2" onSubmit={(e) => { e.preventDefault(); void ask(); }}>
            <input value={text} onChange={(e) => setText(e.target.value)} aria-label="Tu pregunta" placeholder="Escríbeme lo que sea" enterKeyHint="send" autoComplete="off" maxLength={admin ? 1000 : 200}
              className="h-12 min-w-0 flex-1 rounded-[14px] bg-secondary px-4 text-[17px] outline-none placeholder:text-muted-foreground focus-visible:ring-2 focus-visible:ring-ring" />
            <Button type="submit" size="icon" variant="hero" aria-label="Enviar" disabled={!text.trim() || thinking} className="h-12 w-12 shrink-0 !rounded-[14px]"><ArrowUp className="h-5 w-5" /></Button>
          </form>
        }
      >
        <div className="flex min-h-0 flex-1 flex-col gap-3 overflow-y-auto pb-4" role="log" aria-live="polite">
          <div className="flex items-end gap-2.5">
            <img src={face} alt="" className="h-9 w-9 shrink-0 rounded-full object-cover" />
            <p className={cn(bubble, "bg-secondary")}>{admin ? ADMIN_HELLO : HELP_HELLO}</p>
          </div>
          {lines.map((line, i) => line.mine
            ? <p key={i} className={cn(bubble, "self-end bg-foreground text-background")}>{line.text}</p>
            : (
              <div key={i} className="flex items-end gap-2.5">
                <img src={face} alt="" className="h-9 w-9 shrink-0 rounded-full object-cover" />
                <div className={cn(bubble, "bg-secondary")}>
                  <p className="whitespace-pre-line">{line.text}</p>
                  {line.section && onOpenSection && (
                    <Button className="mt-3 w-full" onClick={() => { void hapticTap(); setOpen(false); onOpenSection(line.section!); }}>Abrir {ADMIN_TOPICS.find((item) => item.section === line.section)?.title}</Button>
                  )}
                  {!!line.steps?.length && (
                    <Button className="mt-3 w-full" onClick={() => { void hapticTap(); setOpen(false); onShow?.(line.steps ?? []); }}>Enséñamelo</Button>
                  )}
                </div>
              </div>
            ))}
          {thinking && (
            <div className="flex items-end gap-2.5" aria-label="Pensando">
              <img src={face} alt="" className="h-9 w-9 shrink-0 rounded-full object-cover" />
              <p aria-hidden className={cn(bubble, "flex h-11 items-center gap-1.5 bg-secondary")}>{[0, 1, 2].map((i) => <span key={i} className="h-2 w-2 animate-pulse rounded-full bg-muted-foreground" style={{ animationDelay: `${i * 180}ms` }} />)}</p>
            </div>
          )}
          <div ref={end} />
        </div>
      </ResponsiveSheet>
    </>
  );
}
