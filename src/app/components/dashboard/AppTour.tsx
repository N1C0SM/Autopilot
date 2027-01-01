import { useEffect, useRef, useState } from "react";
import * as Dialog from "@radix-ui/react-dialog";
import { Link } from "react-router-dom";
import Mascot from "@/app/components/dashboard/Mascot";
import PlusPerkList from "@/app/components/dashboard/PlusPerkList";
import ComicCard, { StepDots } from "@/app/components/dashboard/ComicCard";
import { Button } from "@/shared/components/ui/button";
import { hapticNotify, hapticSelection, hapticTap } from "@/shared/lib/native";
import { cn } from "@/shared/lib/utils";
import TourWorkout from "@/app/components/dashboard/TourWorkout";
import { TOUR_CORE, type HelpStep } from "@/shared/lib/helpTopics";
import { TOUR_FRESH, TOUR_HINTS, TOUR_PAGES, TOUR_PRAISE, TOUR_PLUS, type TourSection } from "@/shared/lib/plusWelcome";

const press = (id: string) => document.querySelector<HTMLElement>(`[data-tour="${id}"]`)?.click();

interface Props {
  /** Se ha abierto solo, en una cuenta nueva: la pantera no se vuelve a presentar. */
  fresh?: boolean;
  /** Solo estos pasos (los ha pedido el chat); en una cuenta nueva, lo principal. */
  steps?: readonly HelpStep[];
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
 * Recorrido por la app (`AppTour` en la app): va sobre las pantallas de verdad. La pantera dice qué
 * tocar, lo tocas tú (se ilumina), te felicita y sigue sola con lo siguiente. Nada se guarda. Al final, Plus con la compra ahí mismo.
 */
export default function AppTour({ fresh = false, steps, plusPrice, nutrition, onShow, onBuy, onClose, onStart }: Props) {
  const [index, setIndex] = useState(0);
  const [buying, setBuying] = useState(false);
  /** Lo que te toca pulsar ahora, y dónde está. */
  const [awaiting, setAwaiting] = useState<string | null>(null);
  const [spot, setSpot] = useState<{ x: number; y: number; width: number; height: number } | null>(null);
  const [missed, setMissed] = useState(0);
  const [praise, setPraise] = useState<string | null>(null);
  const [hurry, setHurry] = useState(0);
  /** Lo que ya has hecho en el entreno de práctica. */
  const [did, setDid] = useState<string[]>([]);
  const touchX = useRef<number | null>(null);
  // Con Plus activo (o en campaña) se enseñan también tus comidas.
  const all = plusPrice || !nutrition ? TOUR_PAGES.filter((item) => !item.nutrition && (!item.plus || plusPrice)) : TOUR_PAGES.filter((item) => !item.plus);
  // Lo que ha pedido el chat, en su orden y con las palabras que ha elegido para ti (en Amigos ya estás dentro: «toca arriba» no vale).
  const asked = (steps ?? []).flatMap(({ title, say }) => TOUR_PAGES.filter((item) => item.title === title).map((item) => (say && item.section !== "friends" ? { ...item, detail: say } : item)));
  const pages = asked.length ? asked : fresh ? all.filter((item) => TOUR_CORE.includes(item.title)) : all;
  const count = pages.length + (plusPrice && !steps ? 1 : 0);
  const onPlus = index >= pages.length;
  const shown = pages[Math.min(index, pages.length - 1)];
  const page = fresh && index === 0 ? { ...shown, ...TOUR_FRESH } : shown;

  const show = useRef(onShow);
  show.current = onShow;
  const first = pages[0].section;
  useEffect(() => { show.current(first); }, [first]);

  // La app cambia de pestaña tal cual; los que se mueven son la pantera y la tortuga.
  const go = (to: number) => {
    if (to < 0) return;
    if (to >= count) { onClose(); return; }
    void hapticSelection();
    if (to < pages.length) show.current(pages[to].section);
    setAwaiting(null); setSpot(null); setPraise(null); setHurry(0);
    setIndex(to);
  };

  /** La pantera ya se ha apartado: te toca a ti. Lo que haya que pulsar se busca y se ilumina. */
  const wait = () => { const id = page.taps?.[0]; if (id && !praise) setAwaiting(id); };
  useEffect(() => {
    if (!awaiting) return;
    const find = () => document.querySelector<HTMLElement>(`[data-tour="${awaiting}"]`);
    let tries = 0;
    let centered = false;
    const follow = window.setInterval(() => {
      const box = find()?.getBoundingClientRect();
      // Hoy no hay nada que pulsar (semana hecha): se cuenta y se sigue con la flecha.
      if (!box || !box.width) { if (++tries > 20) window.clearInterval(follow); return; }
      if (!centered) { centered = true; if (box.top < 70 || box.bottom > window.innerHeight - 190) find()?.scrollIntoView({ block: "center" }); return; }
      setSpot((old) => (old && old.x === box.x && old.y === box.y && old.width === box.width ? old : { x: box.x, y: box.y, width: box.width, height: box.height }));
    }, 90);
    return () => window.clearInterval(follow);
  }, [awaiting]);

  // «Aquí están tus rutinas» y «Crea la tuya» van sobre las tuyas, no sobre la Comunidad.
  useEffect(() => {
    if (page.section !== "training" || page.taps?.[0] === "trainTab") return;
    const timer = window.setTimeout(() => document.querySelector<HTMLElement>('[data-tour="planTab"][aria-selected="false"], [data-tour="planBack"]')?.click(), 250);
    return () => window.clearTimeout(timer);
  }, [page.section, page.taps]);

  // Hoy, siempre por el día de hoy (salvo al volver a él, que lo tocas tú).
  const homeStep = page.section === "home" && page.scene !== "workout" && page.taps?.[0] !== "today";
  useEffect(() => {
    if (!homeStep) return;
    const timer = window.setTimeout(() => press("today"), 250);
    return () => window.clearTimeout(timer);
  }, [homeStep, index]);

  const nextRef = useRef(() => {});
  nextRef.current = () => go(index + 1);
  useEffect(() => {
    if (!praise) return;
    const timer = window.setTimeout(() => nextRef.current(), 1900);
    return () => window.clearTimeout(timer);
  }, [praise]);

  const succeed = (id: string) => {
    void hapticNotify("success");
    window.dispatchEvent(new CustomEvent("autopilot:tour-tap", { detail: id }));
    if (page.scene === "workout") setDid((list) => [...list, id]);
    setAwaiting(null); setSpot(null);
    setPraise(TOUR_PRAISE[index % TOUR_PRAISE.length]);
  };
  /** «Desliza la tarjeta»: pasa de día (en los extremos de la semana, hacia el otro lado). */
  const swipeDay = (forward: boolean) => {
    const days = [...(document.querySelector('[data-tour="today"]')?.parentElement?.children ?? [])] as HTMLElement[];
    const at = days.findIndex((day) => day.getAttribute("aria-pressed") === "true"), step = forward ? 1 : -1;
    (days[at + step] ?? days[at - step])?.click();
    succeed("day");
  };

  /** Tu toque: si das donde toca, cuenta; si no, el foco avisa. */
  const touch = (x: number, y: number) => {
    if (onPlus || praise) return;
    if (!awaiting || !spot) { setHurry((n) => n + 1); return; }
    const pad = 12;
    // La tarjeta se desliza; con ratón vale un clic.
    if (awaiting === "day" && window.matchMedia?.("(pointer: coarse)").matches) { void hapticNotify("warning"); setMissed((n) => n + 1); return; }
    if (x < spot.x - pad || x > spot.x + spot.width + pad || y < spot.y - pad || y > spot.y + spot.height + pad) { void hapticNotify("warning"); setMissed((n) => n + 1); return; }
    if (awaiting === "day") { swipeDay(true); return; }
    if (awaiting === "trainTab" || awaiting === "today") press(awaiting);
    succeed(awaiting);
  };

  return (
    <Dialog.Root open onOpenChange={(open) => { if (!open) onClose(); }}>
      <Dialog.Portal>
        <Dialog.Content
          aria-describedby={undefined}
          className={`fixed inset-0 z-[70] text-foreground outline-none animate-in fade-in duration-300 ${onPlus ? "on-dark overflow-y-auto bg-background" : "touch-none overflow-hidden"}`}
          onOpenAutoFocus={(e) => { e.preventDefault(); (e.currentTarget as HTMLElement | null)?.focus(); }}
          onKeyDown={(e) => { if (!onPlus) { if (e.key === "ArrowRight") go(index + 1); if (e.key === "ArrowLeft") go(index - 1); } }}
          onTouchStart={(e) => { touchX.current = e.touches[0].clientX; }}
          onTouchEnd={(e) => {
            const dx = e.changedTouches[0].clientX - (touchX.current ?? e.changedTouches[0].clientX);
            if (onPlus || Math.abs(dx) <= 50) return;
            if (awaiting === "day") { if (!praise) swipeDay(dx < 0); return; }
            go(index + (dx < 0 ? 1 : -1));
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
              {page.scene === "workout" && <TourWorkout did={did} />}
              {spot && (
                <div aria-hidden key={missed} className={cn("tour-spot pointer-events-none fixed rounded-[18px]", missed > 0 && "missed")}
                  style={{ left: spot.x - 6, top: spot.y - 6, width: spot.width + 12, height: spot.height + 12 }} />
              )}
              <div aria-hidden className="absolute inset-0" onClick={(e) => touch(e.clientX, e.clientY)} />
              <div className="on-dark text-foreground absolute inset-x-4 bottom-[calc(var(--safe-bottom)+84px)] mx-auto lg:bottom-6 max-w-[480px]">
                <ComicCard panther={page.panther} turtle={page.turtle} ask={page.ask} reply={page.reply} title={page.title} detail={page.detail} hint={awaiting && spot ? TOUR_HINTS[awaiting] : page.title} praise={praise} onReady={wait} hurry={hurry} waits={Boolean(page.taps?.length)} index={index} count={count} hello={page.title === TOUR_PAGES[0].title || (fresh && index === 0)} last={steps ? "Listo" : "Empezar"} onSkip={onClose} onNext={() => go(index + 1)} onStart={fresh && index === 0 ? onStart : undefined} />
              </div>
            </>
          )}
        </Dialog.Content>
      </Dialog.Portal>
    </Dialog.Root>
  );
}
