import { useEffect, useLayoutEffect, useRef, useState } from "react";
import { loadImage } from "@/shared/lib/groupChat";
import { cn } from "@/shared/lib/utils";

/** La imagen de un mensaje (`ChatImage` en la app): guarda su sitio mientras llega. */
export default function ChatImage({ id, page = 0, ratio, className }: { id: string; page?: number; ratio?: number | null; className?: string }) {
  const [url, setUrl] = useState<string | null>();
  useEffect(() => { let on = true; void loadImage(id, page).then((value) => { if (on) setUrl(value); }); return () => { on = false; }; }, [id, page]);
  return (
    <span className={`flex items-center justify-center overflow-hidden rounded-[18px] bg-secondary ${className ?? "w-56"}`} style={{ aspectRatio: ratio || 0.8 }}>
      {url ? <img src={url} alt="Imagen" className="h-full w-full object-cover animate-in fade-in" /> : url === null ? <span className="px-4 text-center type-footnote text-muted-foreground">No se ha podido cargar</span> : null}
    </span>
  );
}

/** Varias que se deslizan con el dedo, con sus puntos debajo (`ChatCarousel` en la app). `menu`, las opciones del mensaje junto a los puntos. */
export function Carousel({ count, render, onOpen, menu, start = 0, className }: { count: number; render: (page: number) => React.ReactNode; onOpen?: (page: number) => void; start?: number; menu?: React.ReactNode; className?: string }) {
  const [index, setIndex] = useState(start);
  const box = useRef<HTMLDivElement>(null);
  // En grande se abre por la que has tocado.
  useLayoutEffect(() => { if (start && box.current) box.current.scrollLeft = start * box.current.clientWidth; }, [start]);
  return (
    <div className={cn("flex min-h-0 max-w-full flex-col", className)}>
      <div ref={box} role={onOpen ? "button" : undefined} tabIndex={0} aria-label={`Imagen ${index + 1} de ${count}`} onClick={() => onOpen?.(index)}
        onKeyDown={(event) => {
          if (event.key === "Enter" && onOpen) { onOpen(index); return; }
          const step = event.key === "ArrowRight" ? 1 : event.key === "ArrowLeft" ? -1 : 0;
          if (step) { event.preventDefault(); box.current?.scrollBy({ left: step * box.current.clientWidth, behavior: "smooth" }); }
        }}
        onScroll={(event) => { const el = event.currentTarget; if (el.clientWidth) setIndex(Math.min(count - 1, Math.max(0, Math.round(el.scrollLeft / el.clientWidth)))); }}
        className="flex min-h-0 w-full snap-x snap-mandatory overflow-x-auto overscroll-x-contain rounded-[18px] outline-none [scrollbar-width:none] focus-visible:ring-1 focus-visible:ring-foreground/25 [&::-webkit-scrollbar]:hidden">
        {Array.from({ length: count }, (_, page) => <div key={page} className="flex w-full min-w-full shrink-0 snap-start snap-always items-center justify-center">{render(page)}</div>)}
      </div>
      <div className="flex min-h-7 items-center justify-center gap-[6px]">
        {menu && <span className="w-9" />}
        <span className="flex flex-1 items-center justify-center gap-[6px]" aria-hidden="true">
          {Array.from({ length: count }, (_, page) => <span key={page} className={cn("h-[6px] w-[6px] rounded-full", page === index ? "bg-foreground" : "bg-foreground/20")} />)}
        </span>
        {menu}
      </div>
    </div>
  );
}
