import { forwardRef, useState, type ReactNode } from "react";
import { useAccountLongPress } from "@/shared/hooks/useAccountLongPress";
import { supportsMultipleAccounts } from "@/shared/lib/platform";
import { BookOpen, ChevronLeft } from "lucide-react";
import NavBar from "@/shared/components/native/NavBar";
import { hapticTap } from "@/shared/lib/native";
import { NAV_ACTION_ID } from "@/shared/lib/settingsPages";

interface Props {
  title: string;
  profileName?: string;
  profileAvatar?: string;
  /** Mensajes de tus grupos sin leer. */
  unread?: number;
  onSettings?: () => void;
  /** Entrada a Recursos. Solo se pinta si el Dashboard pasa el handler. */
  onResources?: () => void;
  /** El título pequeño se oculta mientras el título grande está a la vista. */
  titleVisible?: boolean;
  /** Material y línea inferior: solo con contenido bajo la barra. */
  solid?: boolean;
  /** Falso cuando la pantalla ya muestra un título grande como encabezado. */
  titleAsHeading?: boolean;
  /** Hoy (diseño de ChatGPT): el AP y AUTOPILOT a la izquierda, sin título pequeño. */
  brand?: boolean;
  /** La pregunta, en la cápsula con tu foto. */
  action?: ReactNode;
  /** La racha, a la izquierda, como en la app. */
  leading?: ReactNode;
  /** Pantalla abierta desde otra: la flecha del sistema y nada más (Ajustes). */
  back?: { label: string; onClick: () => void };
}

const HeaderAvatar = ({ name, src }: { name?: string; src?: string }) => {
  const [failed, setFailed] = useState(false);
  return (
    <span className="flex h-[30px] w-[30px] items-center justify-center overflow-hidden rounded-full bg-secondary ring-1 ring-foreground/15">
      {src && !failed ? (
        <img loading="lazy" decoding="async" src={src} alt="" className="h-full w-full object-cover" onError={() => setFailed(true)} />
      ) : (
        <span aria-hidden="true" className="type-footnote font-semibold text-foreground">
          {(name || "?").charAt(0).toUpperCase()}
        </span>
      )}
    </span>
  );
};

const MobileHeader = forwardRef<HTMLElement, Props>(
  ({ title, profileName, profileAvatar, unread = 0, onSettings, onResources, titleVisible = true, solid = true, titleAsHeading = true, brand = false, action, leading, back }, ref) => {
    // Mantener pulsado el avatar abre «¿Quién entrena?» (solo apps nativas).
    const longPress = useAccountLongPress();
    return (
      <NavBar
        ref={ref}
        className="fixed left-0 right-0 top-0 md:hidden"
        title={brand ? undefined : title}
        titleVisible={titleVisible}
        // 12-2026: sin el AP en la cabecera, como las apps de Apple (el logo ya está en el icono).
        leading={back ? (
          <button type="button" onClick={back.onClick} aria-label={`Volver a ${back.label}`} className="ml-2 flex h-11 w-11 items-center justify-center rounded-full tabbar-glass transition-opacity active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
            <ChevronLeft className="-ml-0.5 h-6 w-6" strokeWidth={2.25} aria-hidden="true" />
          </button>
        ) : leading ? <div className="ml-2">{leading}</div> : undefined}
        titleAsHeading={titleAsHeading}
        solid={solid}
        trailing={back ? <div id={NAV_ACTION_ID} className="mr-2 flex" /> : (
          <div className="tabbar-glass mr-2 flex h-11 items-center rounded-full px-1">
            {onResources && (
              <button
                type="button"
                onClick={() => {
                  void hapticTap();
                  onResources();
                }}
                aria-label="Recursos"
                className="flex h-11 w-11 shrink-0 items-center justify-center text-foreground transition-opacity active:opacity-60"
              >
                <span className="flex h-[30px] w-[30px] items-center justify-center">
                  <BookOpen className="h-[17px] w-[17px]" strokeWidth={1.5} />
                </span>
              </button>
            )}
            {action}
            <button
              type="button"
              onClick={() => {
                if (longPress.consumed()) return;
                void hapticTap();
                onSettings?.();
              }}
              {...longPress.handlers}
              aria-label={`Perfil y ajustes${unread ? `, ${unread === 1 ? "1 mensaje nuevo" : `${unread} mensajes nuevos`}` : ""}${supportsMultipleAccounts() ? ". Mantén pulsado para cambiar de cuenta" : ""}`}
              className="relative flex h-11 w-11 shrink-0 items-center justify-center rounded-full transition-opacity active:opacity-60"
            >
              <HeaderAvatar key={profileAvatar} name={profileName} src={profileAvatar} />
              {unread > 0 && <span aria-hidden="true" className="absolute right-1 top-1 h-3 w-3 rounded-full border-2 border-background bg-[hsl(var(--brand))]" />}
            </button>
          </div>
        )}
      />
    );
  },
);
MobileHeader.displayName = "MobileHeader";

export default MobileHeader;
