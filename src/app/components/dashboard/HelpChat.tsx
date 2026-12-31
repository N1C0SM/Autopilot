import { useEffect, useRef, useState } from "react";
import { ArrowUp } from "lucide-react";
import pantera from "@/shared/assets/avatares/pantera.jpg";
import ResponsiveSheet from "@/app/components/dashboard/ResponsiveSheet";
import { Button } from "@/shared/components/ui/button";
import { findHelp, HELP_HELLO, HELP_START, HELP_TOPICS, HELP_UNKNOWN, type HelpTopic } from "@/shared/lib/helpTopics";
import { TOUR_PAGES } from "@/shared/lib/plusWelcome";
import { hapticSelection, hapticTap } from "@/shared/lib/native";
import { cn } from "@/shared/lib/utils";

interface Props {
  hasPlus: boolean;
  /** Con cuatro pestañas la barra llega hasta los lados: el botón sube encima. */
  raised?: boolean;
  /** Los pasos del recorrido que lo enseñan («*», entero). */
  onShow: (steps: readonly string[]) => void;
}
interface Line { mine: boolean; text: string; topic?: HelpTopic | null }

/** Lo que se puede enseñar en esta pantalla (hay pasos que solo existen en la app). */
const showable = (topic: HelpTopic, hasPlus: boolean) =>
  topic.steps.filter((step) => step === "*" || TOUR_PAGES.some((page) => page.title === step && !(hasPlus ? page.plus : page.nutrition)));

/** La pantera, siempre a mano (`HelpChat` en la app): le preguntas, te dice si se puede y te lo enseña sobre la pantalla. */
export default function HelpChat({ hasPlus, raised, onShow }: Props) {
  const [open, setOpen] = useState(false);
  const [lines, setLines] = useState<Line[]>([]);
  const [text, setText] = useState("");
  const end = useRef<HTMLDivElement>(null);
  useEffect(() => { end.current?.scrollIntoView?.({ block: "end", behavior: "smooth" }); }, [lines]);

  const ask = (said: string, topic = findHelp(said)) => {
    if (!said.trim()) return;
    void hapticTap();
    setText("");
    setLines((old) => [...old, { mine: true, text: said.trim() }, { mine: false, text: topic ? (!hasPlus && topic.free) || topic.answer : HELP_UNKNOWN, topic }]);
  };
  const last = lines[lines.length - 1];
  const asked = new Set(lines.map((line) => line.text));
  const chips = !last || !last.topic ? HELP_TOPICS.filter((topic) => HELP_START.includes(topic.id) && !asked.has(topic.question)) : [];
  const bubble = "max-w-[84%] rounded-[20px] px-4 py-2.5 type-body animate-in fade-in slide-in-from-bottom-1 duration-300";

  return (
    <>
      {!open && <button
        type="button" data-tour="help" aria-label="Preguntar a la pantera" aria-haspopup="dialog"
        onClick={() => { void hapticSelection(); setOpen(true); }}
        className="fixed left-3 z-[51] h-12 w-12 overflow-hidden rounded-full border-2 border-background bg-secondary transition-transform duration-150 active:scale-95 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring md:left-auto md:right-6"
        style={{ bottom: `calc(max(env(safe-area-inset-bottom, 0px), var(--mobile-nav-offset)) + ${raised ? "var(--mobile-nav-height) + 12px" : "2px"})` }}
      >
        <img src={pantera} alt="" className="h-full w-full object-cover" />
      </button>}
      <ResponsiveSheet
        open={open} onOpenChange={setOpen} title="Pregúntame"
        footer={
          <form className="flex items-center gap-2" onSubmit={(e) => { e.preventDefault(); ask(text); }}>
            <input value={text} onChange={(e) => setText(e.target.value)} aria-label="Tu pregunta" placeholder="¿Cómo cambio un ejercicio?" enterKeyHint="send" autoComplete="off" maxLength={200}
              className="h-12 min-w-0 flex-1 rounded-[14px] bg-secondary px-4 text-[17px] outline-none placeholder:text-muted-foreground focus-visible:ring-2 focus-visible:ring-ring" />
            <Button type="submit" size="icon" variant="hero" aria-label="Enviar" disabled={!text.trim()} className="h-12 w-12 shrink-0"><ArrowUp className="h-5 w-5" /></Button>
          </form>
        }
      >
        <div className="flex min-h-0 flex-1 flex-col gap-3 overflow-y-auto pb-4" role="log" aria-live="polite">
          <div className="flex items-end gap-2.5">
            <img src={pantera} alt="" className="h-9 w-9 shrink-0 rounded-full object-cover" />
            <p className={cn(bubble, "bg-secondary")}>{HELP_HELLO}</p>
          </div>
          {lines.map((line, i) => line.mine
            ? <p key={i} className={cn(bubble, "self-end bg-foreground text-background")}>{line.text}</p>
            : (
              <div key={i} className="flex items-end gap-2.5">
                <img src={pantera} alt="" className="h-9 w-9 shrink-0 rounded-full object-cover" />
                <div className={cn(bubble, "bg-secondary")}>
                  <p>{line.text}</p>
                  {line.topic && showable(line.topic, hasPlus).length > 0 && (
                    <Button className="mt-3 w-full" onClick={() => { void hapticTap(); setOpen(false); onShow(showable(line.topic as HelpTopic, hasPlus)); }}>Enséñamelo</Button>
                  )}
                </div>
              </div>
            ))}
          {chips.length > 0 && (
            <div className="flex flex-wrap gap-2 pl-[46px]">
              {chips.map((topic) => (
                <button key={topic.id} type="button" onClick={() => ask(topic.question, topic)}
                  className="min-h-11 rounded-[14px] border border-border px-3.5 text-left type-subhead font-semibold transition-colors active:bg-secondary">{topic.question}</button>
              ))}
            </div>
          )}
          <div ref={end} />
        </div>
      </ResponsiveSheet>
    </>
  );
}
