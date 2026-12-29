import { useEffect, useState } from "react";
import Mascot from "@/app/components/dashboard/Mascot";
import { cn } from "@/shared/lib/utils";

/** Va diciendo `text` letra a letra; `talking` mientras habla (mueve la boca). */
function useSpeech(text: string, delay: number) {
  const [said, setSaid] = useState(0);
  useEffect(() => {
    if (window.matchMedia?.("(prefers-reduced-motion: reduce)").matches) { setSaid(text.length); return; }
    setSaid(0);
    let n = 0;
    let typing = 0;
    const start = window.setTimeout(() => {
      typing = window.setInterval(() => { n += 1; setSaid(n); if (n >= text.length) window.clearInterval(typing); }, 30);
    }, delay);
    return () => { window.clearTimeout(start); window.clearInterval(typing); };
  }, [text, delay]);
  return { said, talking: said > 0 && said < text.length };
}

/**
 * La pantera que habla: dice la pregunta letra a letra moviendo la boca y, cuando respondes, salta a otro gesto y te
 * contesta. `big` la pone en grande con el bocadillo encima (bienvenida y saludo). Igual que `PantherSays` en la app.
 */
export default function PantherSays({ panther, title, detail = "", reply, big = false, heading = true }: {
  panther: string; title: string; detail?: string; reply?: string | null; big?: boolean; heading?: boolean;
}) {
  const line = reply ?? detail;
  const question = useSpeech(title, 450);
  const second = useSpeech(line, reply ? 120 : 450 + title.length * 30 + 200);
  const pose = reply ? (panther === "pantera-anima" ? "pantera-explica" : "pantera-anima") : panther;
  const typed = (text: string, n: number) => <><span className="sr-only">{text}</span><span aria-hidden="true">{text.slice(0, n)}<span className="opacity-0">{text.slice(n)}</span></span></>;
  const Title = heading ? "h1" : "p";
  return (
    <div className={cn("flex", big ? "flex-col-reverse items-center gap-4" : "items-center gap-2")}>
      <Mascot key={pose} name={pose} from={big ? "drop" : "left"} talking={question.talking || second.talking} className={big ? "h-[min(46vh,380px)] w-[330px] max-w-full" : "-ml-2 h-[156px] w-[138px] shrink-0"} />
      <div className={cn("relative rounded-card bg-card px-4 py-3.5 before:absolute before:h-[18px] before:w-[18px] before:rotate-45 before:rounded-[3px] before:bg-card", big ? "text-center before:-bottom-[7px] before:left-1/2 before:-translate-x-1/2" : "before:-left-[7px] before:top-1/2 before:-translate-y-1/2")}>
        <Title className={cn("relative", big ? "type-title1" : "type-title2")}>{typed(title, question.said)}</Title>
        {line ? <p aria-live="polite" className={cn("relative mt-1 type-body", reply ? "font-semibold text-primary" : "text-muted-foreground")}>{typed(line, second.said)}</p> : null}
      </div>
    </div>
  );
}
