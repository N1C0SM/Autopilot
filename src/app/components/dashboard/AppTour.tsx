import { useEffect, useRef, useState } from "react";
import * as Dialog from "@radix-ui/react-dialog";
import { Link } from "react-router-dom";
import Mascot from "@/app/components/dashboard/Mascot";
import PlusPerkList from "@/app/components/dashboard/PlusPerkList";
import ComicCard, { StepDots } from "@/app/components/dashboard/ComicCard";
import { Button } from "@/shared/components/ui/button";
import { hapticSelection, hapticTap } from "@/shared/lib/native";
import { TOUR_FRESH, TOUR_PAGES, TOUR_PLUS, type TourSection } from "@/shared/lib/plusWelcome";

interface Props {
  /** Se ha abierto solo, en una cuenta nueva: la pantera no se vuelve a presentar. */
  fresh?: boolean;
  /** Precio de Plus ya escrito («14,99 €»); sin él no se ofrece (ya lo tienes, campaña, plan oculto o iPhone). */
  plusPrice: string | null;
  nutrition: boolean;
  onShow: (section: TourSection) => void;
  onBuy: () => Promise<void> | void;
  onClose: () => void;
  /** Empieza el entreno de hoy (cuenta nueva con una sesión pendiente). */
  onStart?: () => void;
}

/**
 * Recorrido por la app (`AppTour` en la app): va sobre las pantallas de verdad. El panel cambia solo a cada pestaña y
 * una tarjeta la explica: la tortuga pregunta y la pantera, la mascota, responde. Al final, Plus con la compra ahí mismo.
 */
export default function AppTour({ fresh = false, plusPrice, nutrition, onShow, onBuy, onClose, onStart }: Props) {
  const [index, setIndex] = useState(0);
  const [buying, setBuying] = useState(false);
  const touchX = useRef<number | null>(null);
  // Con Plus activo (o en campaña) se enseñan también tus comidas.
  const pages = plusPrice || !nutrition ? TOUR_PAGES.filter((item) => !item.nutrition && (!item.plus || plusPrice)) : TOUR_PAGES.filter((item) => !item.plus);
  const count = pages.length + (plusPrice ? 1 : 0);
  const onPlus = index >= pages.length;
  const shown = pages[Math.min(index, pages.length - 1)];
  const page = fresh && index === 0 ? { ...shown, ...TOUR_FRESH } : shown;

  const show = useRef(onShow);
  show.current = onShow;
  useEffect(() => { show.current(TOUR_PAGES[0].section); }, []);

  // La app cambia de pestaña tal cual; los que se mueven son la pantera y la tortuga.
  const go = (to: number) => {
    if (to < 0) return;
    if (to >= count) { onClose(); return; }
    void hapticSelection();
    if (to < pages.length) show.current(pages[to].section);
    setIndex(to);
  };

  return (
    <Dialog.Root open onOpenChange={(open) => { if (!open) onClose(); }}>
      <Dialog.Portal>
        <Dialog.Content
          aria-describedby={undefined}
          className={`on-dark fixed inset-0 z-[70] text-foreground outline-none animate-in fade-in duration-300 ${onPlus ? "overflow-y-auto bg-background" : "touch-none overflow-hidden"}`}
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
              <div aria-hidden className="soft-glow pointer-events-none fixed inset-x-0 top-0 h-[60dvh]" />
              <div className="relative flex items-center justify-between">
                <StepDots index={index} count={count} />
                <button type="button" onClick={onClose} className="min-h-11 type-subhead font-semibold text-muted-foreground transition-opacity active:opacity-60">Seguir gratis</button>
              </div>
              <div className="relative flex flex-1 flex-col items-center justify-center gap-[18px]">
                <div className="relative">
                  <Mascot name="choca" className="h-[170px]" />
                  <p className="comic-bubble absolute -right-24 top-0 rounded-2xl bg-white px-3 py-2 type-footnote font-semibold text-black">{TOUR_PLUS.ask}</p>
                </div>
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
                <p className="type-caption1 text-muted-foreground">Se pide tarjeta y no se cobra nada hasta el día 8. Se renueva cada mes hasta que lo canceles en Ajustes › Suscripción.</p>
                <p className="flex justify-center gap-4 type-footnote font-semibold text-muted-foreground">
                  <Link to="/legal/terminos">Términos</Link><Link to="/legal/privacidad">Privacidad</Link>
                </p>
              </div>
            </div>
          ) : (
            <>
              <div className="absolute inset-x-4 bottom-[calc(var(--safe-bottom)+84px)] mx-auto lg:bottom-6 max-w-[480px]">
                <ComicCard panther={page.panther} turtle={page.turtle} ask={page.ask} reply={page.reply} title={page.title} detail={page.detail} index={index} count={count} last="Empezar" onSkip={onClose} onNext={() => go(index + 1)} onStart={fresh && index === 0 ? onStart : undefined} />
              </div>
            </>
          )}
        </Dialog.Content>
      </Dialog.Portal>
    </Dialog.Root>
  );
}
