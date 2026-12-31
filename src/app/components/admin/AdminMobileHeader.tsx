import { useLayoutEffect, useRef, useState, type ReactNode, type RefObject } from "react";
import { ChevronLeft } from "lucide-react";
import NavBar from "@/shared/components/native/NavBar";
import { Avatar, AvatarFallback, AvatarImage } from "@/shared/components/ui/avatar";
import { useAccountLongPress } from "@/shared/hooks/useAccountLongPress";
import { avatarSrc } from "@/shared/lib/avatarChoices";
import { hapticTap } from "@/shared/lib/native";

interface Props {
  title: string;
  /** Contenido desplazable: su primer titular (`data-nav-title` o `h1`) decide cuándo se ve el título de la barra. */
  contentRef: RefObject<HTMLElement>;
  /** Cambia al cambiar de pantalla, para volver a medir. */
  layoutKey: string;
  onBack?: () => void;
  backLabel?: string;
  /** Tu foto abre «Mi cuenta», como en la app de entrenar. */
  onAccount: () => void;
  name?: string;
  /** El chat, junto a tu foto. */
  help?: ReactNode;
  avatar?: string;
}

/**
 * Como `titleInContent` de MobileAppShell, pero con el scroll del documento:
 * el título pequeño solo aparece cuando el titular del contenido pasa bajo la barra.
 */
function useContentTitleState(contentRef: RefObject<HTMLElement>, barRef: RefObject<HTMLElement>, layoutKey: string) {
  const [state, setState] = useState({ scrolled: false, collapsed: false, hasHeading: true });

  useLayoutEffect(() => {
    let frame = 0;
    const measure = () => {
      frame = 0;
      const content = contentRef.current;
      const bar = barRef.current;
      if (!content || !bar || bar.getClientRects().length === 0) return;
      const barBottom = bar.getBoundingClientRect().bottom;
      const heading =
        Array.from(content.querySelectorAll<HTMLElement>("[data-nav-title], h1")).find(
          (element) => element.getClientRects().length > 0,
        ) ?? null;
      const scrolled = content.getBoundingClientRect().top < barBottom - 2;
      const collapsed = heading ? heading.getBoundingClientRect().bottom <= barBottom + 4 : true;
      const hasHeading = heading !== null;
      setState((prev) =>
        prev.scrolled === scrolled && prev.collapsed === collapsed && prev.hasHeading === hasHeading
          ? prev
          : { scrolled, collapsed, hasHeading },
      );
    };
    const schedule = () => {
      if (!frame) frame = requestAnimationFrame(measure);
    };
    measure();
    window.addEventListener("scroll", schedule, { passive: true, capture: true });
    window.addEventListener("resize", schedule);
    // Las secciones se cargan bajo demanda: el titular puede aparecer después.
    const observer = typeof ResizeObserver === "undefined" ? null : new ResizeObserver(schedule);
    if (contentRef.current) observer?.observe(contentRef.current);
    return () => {
      if (frame) cancelAnimationFrame(frame);
      window.removeEventListener("scroll", schedule, { capture: true });
      window.removeEventListener("resize", schedule);
      observer?.disconnect();
    };
  }, [contentRef, barRef, layoutKey]);

  return state;
}

/** Barra del panel en pantallas estrechas: volver a la izquierda y tu foto a la derecha. Las secciones, en la barra de abajo. */
const AdminMobileHeader = ({ title, contentRef, layoutKey, onBack, backLabel = "Atrás", onAccount, name = "", avatar, help }: Props) => {
  const longPress = useAccountLongPress();
  const barRef = useRef<HTMLElement>(null);
  const { scrolled, collapsed, hasHeading } = useContentTitleState(contentRef, barRef, layoutKey);

  return (
    <NavBar
      ref={barRef}
      className="sticky top-0 md:hidden"
      title={onBack ? <span className="inline-block max-w-[calc(100vw-14.5rem)] truncate align-bottom">{title}</span> : title}
      titleVisible={hasHeading ? collapsed : true}
      titleAsHeading={false}
      solid={scrolled}
      leading={
        onBack ? (
          <button
            type="button"
            onClick={() => { void hapticTap(); onBack(); }}
            className="inline-flex h-11 items-center gap-0.5 pl-0.5 pr-2 transition-opacity active:opacity-60"
          >
            <ChevronLeft className="h-[22px] w-[22px]" strokeWidth={2.5} aria-hidden="true" />
            <span className="type-body">{backLabel}</span>
          </button>
        ) : null
      }
      trailing={
        <div className="flex items-center">
        {help}
        <button
          type="button"
          aria-label="Mi cuenta"
          onClick={(event) => { if (longPress.consumed()) { event.preventDefault(); return; } void hapticTap(); onAccount(); }}
          {...longPress.handlers}
          className="inline-flex h-11 w-11 items-center justify-center transition-opacity active:opacity-60"
        >
          <Avatar className="h-[30px] w-[30px]">
            <AvatarImage src={avatarSrc(avatar ?? "") || undefined} alt="" />
            <AvatarFallback className="type-footnote font-semibold">{(name || "A").charAt(0).toUpperCase()}</AvatarFallback>
          </Avatar>
        </button>
        </div>
      }
    />
  );
};

export default AdminMobileHeader;
