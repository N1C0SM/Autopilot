import { useEffect, useRef, useState } from "react";
import * as Dialog from "@radix-ui/react-dialog";
import { Link } from "react-router-dom";
import Mascot from "@/app/components/dashboard/Mascot";
import PlusPerkList from "@/app/components/dashboard/PlusPerkList";
import { TABS } from "@/app/components/mobile/MobileTabBar";
import { Button } from "@/shared/components/ui/button";
import { hapticSelection, hapticTap } from "@/shared/lib/native";
import { TOUR_PAGES, TOUR_PLUS, type TourSection } from "@/shared/lib/plusWelcome";

const HIGH_FIVE = ["choca"];

interface Props {
  /** Precio de Plus ya escrito («14,99 €»); sin él no se ofrece (ya lo tienes, campaña, plan oculto o iPhone). */
  plusPrice: string | null;
  /** Con barra lateral no hay pestaña a la que apuntar. */
  sidebar: boolean;
  onShow: (section: TourSection) => void;
  onBuy: () => Promise<void> | void;
  onClose: () => void;
}

/**
 * Recorrido por la app (`AppTour` en la app): va sobre las pantallas de verdad. El panel cambia solo a cada pestaña y
 * una tarjeta la explica: la tortuga pregunta y la pantera, la mascota, responde. Al final, Plus con la compra ahí mismo.
 */
export default function AppTour({ plusPrice, sidebar, onShow, onBuy, onClose }: Props) {
  const [index, setIndex] = useState(0);
  const [buying, setBuying] = useState(false);
  const touchX = useRef<number | null>(null);
  const count = TOUR_PAGES.length + (plusPrice ? 1 : 0);
  const onPlus = index >= TOUR_PAGES.length;
  const page = TOUR_PAGES[Math.min(index, TOUR_PAGES.length - 1)];

  const show = useRef(onShow);
  show.current = onShow;
  useEffect(() => { if (!onPlus) show.current(page.section); }, [onPlus, page.section]);

  const go = (to: number) => {
    if (to < 0) return;
    if (to >= count) { onClose(); return; }
    void hapticSelection();
    setIndex(to);
  };
  const tab = TABS.findIndex((t) => t.key === page.tab);

  const dots = (
    <span role="img" aria-label={`Paso ${index + 1} de ${count}`} className="flex items-center gap-1.5">
      {Array.from({ length: count }, (_, i) => (
        <span key={i} className={`h-1.5 rounded-full transition-all duration-300 ${i <= index ? "bg-primary" : "bg-foreground/20"} ${i === index ? "w-5" : "w-[7px]"}`} />
      ))}
    </span>
  );

  return (
    <Dialog.Root open onOpenChange={(open) => { if (!open) onClose(); }}>
      <Dialog.Portal>
        <Dialog.Content
          aria-describedby={undefined}
          className={`on-dark fixed inset-0 z-[70] text-foreground outline-none animate-in fade-in duration-300 ${onPlus ? "overflow-y-auto bg-background" : "touch-none"}`}
          onOpenAutoFocus={(e) => { e.preventDefault(); (e.currentTarget as HTMLElement | null)?.focus(); }}
          onKeyDown={(e) => { if (!onPlus) { if (e.key === "ArrowRight") go(index + 1); if (e.key === "ArrowLeft") go(index - 1); } }}
          onTouchStart={(e) => { touchX.current = e.touches[0].clientX; }}
          onTouchEnd={(e) => {
            const dx = e.changedTouches[0].clientX - (touchX.current ?? e.changedTouches[0].clientX);
            if (!onPlus && Math.abs(dx) > 50) go(index + (dx < 0 ? 1 : -1));
          }}
        >
          {onPlus ? (
            <div className="relative mx-auto flex min-h-full w-full max-w-[520px] flex-col px-5 pb-[calc(var(--safe-bottom)+16px)] pt-[calc(var(--safe-top)+8px)] text-center">
              <div aria-hidden className="pointer-events-none fixed inset-x-0 top-0 h-[420px] bg-[radial-gradient(circle_at_top,hsl(var(--primary)/0.22),transparent_70%)]" />
              <div className="relative flex items-center justify-between">
                {dots}
                <button type="button" onClick={onClose} className="min-h-11 type-subhead font-semibold text-muted-foreground transition-opacity active:opacity-60">Seguir gratis</button>
              </div>
              <div className="relative flex flex-1 flex-col items-center justify-center gap-[18px]">
                <Mascot poses={HIGH_FIVE} className="h-[170px]" />
                <div className="space-y-1.5">
                  <Dialog.Title className="type-figure text-[28px]">{TOUR_PLUS.title}</Dialog.Title>
                  <p className="type-body text-muted-foreground">{TOUR_PLUS.detail}</p>
                </div>
                <PlusPerkList delay={250} />
              </div>
              <div className="relative mt-[18px] space-y-2.5">
                <p className="type-subhead text-muted-foreground">7 días gratis, después {plusPrice} al mes</p>
                <Button variant="hero" size="lg" className="w-full" disabled={buying} onClick={async () => { void hapticTap(); setBuying(true); await onBuy(); setBuying(false); }}>
                  {buying ? "Un momento…" : "Empezar prueba gratis"}
                </Button>
                <p className="type-caption1 text-muted-foreground">Se pide tarjeta y no se cobra nada hasta el día 8. Se renueva cada mes hasta que lo canceles en Ajustes › Mi plan.</p>
                <p className="flex justify-center gap-4 type-footnote font-semibold text-muted-foreground">
                  <Link to="/legal/terminos">Términos</Link><Link to="/legal/privacidad">Privacidad</Link>
                </p>
              </div>
            </div>
          ) : (
            <>
              {/* La pantalla se ve; solo se oscurece detrás de la tarjeta, y la barra queda a la vista. */}
              <div aria-hidden className={`absolute inset-0 bg-gradient-to-b from-black/10 via-black/60 via-70% ${sidebar ? "to-black/75" : "to-transparent"}`} />
              <div className={`absolute inset-x-4 mx-auto max-w-[480px] ${sidebar ? "bottom-8" : "bottom-[calc(var(--safe-bottom)+var(--mobile-nav-height)+14px)]"}`}>
                <div key={index} className="relative -mb-[26px] flex items-end justify-between px-2.5">
                  <div aria-hidden className="absolute -bottom-10 -left-16 aspect-square w-[340px] bg-[radial-gradient(closest-side,hsl(var(--primary)/0.45),transparent)]" />
                  <Mascot poses={page.panther} className="relative -mr-10 h-[205px] w-[206px] shrink-0" />
                  <div className="relative flex flex-col items-center gap-1.5">
                    <p className="reveal-up max-w-[150px] rounded-2xl bg-white px-3 py-2 text-center type-footnote font-semibold text-black" style={{ animationDelay: "250ms" }}>{page.ask}</p>
                    <Mascot poses={page.turtle} every={page.section === "training" ? 0.9 : 1.9} delay={120} className="h-[150px] w-[150px]" />
                  </div>
                </div>
                <div className="relative rounded-[28px] bg-secondary p-5">
                  <div aria-live="polite" className="space-y-1">
                    <Dialog.Title className="type-title2">{page.title}</Dialog.Title>
                    <p className="type-body text-muted-foreground">{page.detail}</p>
                  </div>
                  <div className="mt-3.5 flex items-center gap-4">
                    {dots}
                    <button type="button" onClick={onClose} className="ml-auto min-h-11 type-subhead font-semibold text-muted-foreground transition-opacity active:opacity-60">Saltar</button>
                    <Button variant="hero" className="min-h-11 px-5" onClick={() => go(index + 1)}>{index === count - 1 ? "Empezar" : "Siguiente"}</Button>
                  </div>
                  {/* La punta señala la pestaña que se está enseñando. */}
                  {!sidebar && <span aria-hidden className="absolute -bottom-1.5 h-4 w-4 -translate-x-1/2 rotate-45 rounded-[3px] bg-secondary transition-[left] duration-300" style={{ left: `calc(10px + (100% - 20px) * ${(tab + 0.5) / TABS.length})` }} />}
                </div>
              </div>
            </>
          )}
        </Dialog.Content>
      </Dialog.Portal>
    </Dialog.Root>
  );
}
