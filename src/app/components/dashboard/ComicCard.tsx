import { useEffect, useState } from "react";
import * as Dialog from "@radix-ui/react-dialog";
import { ArrowRight } from "lucide-react";
import Mascot from "@/app/components/dashboard/Mascot";
import { Button } from "@/shared/components/ui/button";
import { cn } from "@/shared/lib/utils";

/** Por dónde vas: una barra que se llena (con tantos pasos, los puntos no caben). */
export function StepDots({ index, count }: { index: number; count: number }) {
  return (
    <span role="img" aria-label={`Paso ${index + 1} de ${count}`} className="block h-1.5 w-[84px] overflow-hidden rounded-full bg-foreground/20">
      <span className="block h-full rounded-full bg-primary transition-[width] duration-300" style={{ width: `${((index + 1) / count) * 100}%` }} />
    </span>
  );
}

interface Props {
  panther: string; turtle: string; ask: string; reply: string; title: string; detail: string;
  index: number; count: number; last: string;
  onSkip: () => void; onNext: () => void;
  /** Cuenta nueva: entrenar ya, sin ver el recorrido (queda en Ajustes). */
  onStart?: () => void;
}

/**
 * La ficha de cómic del recorrido: la tortuga pregunta, la pantera responde (la ficha es su bocadillo) y la tortuga
 * contesta. Cuando acaban se encogen a una barra, para que se vea la pantalla entera; tocando a la pantera lo repite.
 * El saludo (primer paso) va en grande y no se encoge.
 */
export default function ComicCard({ panther, turtle, ask, reply, title, detail, index, count, last, onSkip, onNext, onStart }: Props) {
  // La pantera habla letra a letra y, al acabar, la tortuga contesta.
  const total = title.length + detail.length;
  const [said, setSaid] = useState(0);
  const [replied, setReplied] = useState(false);
  const [small, setSmall] = useState(false);
  const hello = index === 0;
  useEffect(() => {
    setReplied(false);
    setSmall(false);
    const still = !!window.matchMedia?.("(prefers-reduced-motion: reduce)").matches;
    setSaid(still ? total : 0);
    let n = 0;
    let typing = 0;
    const start = window.setTimeout(() => {
      typing = window.setInterval(() => { n += 2; if (n >= total) window.clearInterval(typing); if (!still) setSaid(Math.min(n, total)); }, 28);
    }, 750);
    const answer = window.setTimeout(() => setReplied(true), 1700 + total * 14);
    const shrink = index === 0 ? 0 : window.setTimeout(() => setSmall(true), 1200 + total * 46);
    return () => { window.clearTimeout(start); window.clearTimeout(answer); window.clearTimeout(shrink); window.clearInterval(typing); };
  }, [index, total]);
  const spoken = (text: string, from: number) => {
    const n = Math.min(Math.max(said - from, 0), text.length);
    return <><span className="sr-only">{text}</span><span aria-hidden>{text.slice(0, n)}<span className="opacity-0">{text.slice(n)}</span></span></>;
  };
  if (small) {
    return (
      <div className="flex h-[60px] items-end gap-2 rounded-full bg-secondary px-4 shadow-[0_4px_28px_rgba(0,0,0,0.45)] animate-in fade-in zoom-in-95 duration-300">
        <Dialog.Title className="sr-only">{title}</Dialog.Title>
        <button type="button" aria-label="Repetir la explicación" onClick={() => setSmall(false)} className="shrink-0"><Mascot name={panther} from="left" className="pointer-events-none h-[66px] w-[66px]" /></button>
        <Button variant="hero" size="icon" aria-label={index === count - 1 ? last : "Siguiente"} className="mb-2 h-11 w-11 shrink-0 rounded-full" onClick={onNext}><ArrowRight className="h-5 w-5" /></Button>
        <p className="comic-bubble beside relative mb-2.5 ml-auto max-w-[180px] rounded-2xl bg-white px-3 py-1.5 text-center type-footnote font-semibold leading-tight text-black">{reply}</p>
        <Mascot name={turtle} from="right" className="h-16 w-16 shrink-0" />
      </div>
    );
  }
  return (
    <>
      <div key={index} className={cn("relative flex items-end justify-between px-2.5", hello ? "mb-2" : "mb-0.5")}>
        <Mascot name={panther} from="left" delay={50} talking={said > 0 && said < total} className={cn("relative shrink-0", hello ? "-mr-10 h-[156px] w-[156px]" : "h-[84px] w-[88px]")} />
        <div className={cn("relative flex items-center", hello ? "flex-col gap-1.5" : "gap-2.5")}>
          <p key={String(replied)} className={cn("comic-bubble relative max-w-[156px] rounded-2xl bg-white px-3 py-2 text-center type-footnote font-semibold text-black", !hello && "beside")}>{replied ? reply : ask}</p>
          <Mascot name={turtle} from="right" delay={160} className={hello ? "h-[116px] w-[116px]" : "h-20 w-20"} />
        </div>
      </div>
      <div className={cn("relative rounded-[28px] bg-secondary before:absolute before:-top-2 before:h-5 before:w-5 before:rotate-45 before:rounded-[3px] before:bg-secondary", hello ? "p-5 before:left-[78px]" : "px-[18px] py-3 before:left-[42px]")}>
        <div className="space-y-1">
          <Dialog.Title className={cn("type-figure", hello ? "text-[28px]" : "text-[21px]")}>{spoken(title, 0)}</Dialog.Title>
          <p className={cn("text-muted-foreground", hello ? "type-body" : "min-h-[2lh] type-subhead")}>{spoken(detail, title.length)}</p>
        </div>
        {onStart ? (
          <div className="mt-4 flex flex-col gap-1.5">
            <Button variant="hero" size="lg" className="w-full" onClick={onStart}>Empezar a entrenar</Button>
            <button type="button" onClick={onNext} className="min-h-11 type-subhead font-semibold text-muted-foreground transition-opacity active:opacity-60">Enséñame la app primero</button>
          </div>
        ) : <div className="mt-2 flex items-center gap-4">
          <StepDots index={index} count={count} />
          <button type="button" onClick={onSkip} className="ml-auto min-h-11 type-subhead font-semibold text-muted-foreground transition-opacity active:opacity-60">Saltar</button>
          <Button variant="hero" className="min-h-11 px-5" onClick={onNext}>{index === count - 1 ? last : "Siguiente"}</Button>
        </div>}
      </div>
    </>
  );
}
