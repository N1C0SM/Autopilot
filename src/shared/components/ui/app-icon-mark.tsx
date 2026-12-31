import { useId } from "react";
import { cn } from "@/shared/lib/utils";

/** AP plegado: la A sube en luz, el palo que comparten las dos letras va en sombra y de él sale la P, en luz. El mismo que `FoldedA` en la app y los iconos (scripts/gen-icon.mjs). Se pinta en este orden: P, palo, A. */
export const ICON_UP = "M112 806L372 232H540L280 806Z";
export const ICON_DOWN = "M446 232H590V806H446Z";
export const ICON_BOWL = "M590 232H716C826 232 912 312 912 424S826 616 716 616H590V488H708C748 488 776 462 776 424S748 360 708 360H590Z";

/** Colores de cada icono: fondo, luz y sombra (los mismos que `THEMES` en scripts/gen-icon.mjs). */
export const ICON_THEMES = {
  autopilot: [["#1A1915", "#0B0A08"], ["#C9D698", "#AFBE78"], ["#566130", "#8D9C59"]],
  amarillo: [["#B9C686", "#9BAA66"], ["#1A1915", "#0B0A08"], ["#49522B", "#262A17"]],
  noche: [["#1A1915", "#0B0A08"], ["#FBF8F1", "#EAE5D9"], ["#878276", "#CBC5B8"]],
  blanco: [["#FBF8F1", "#EAE5D9"], ["#1A1915", "#0B0A08"], ["#7A766B", "#3B3932"]],
  sol: [["#FBF8F1", "#EAE5D9"], ["#87994F", "#71843E"], ["#3E4A20", "#5D6D32"]],
  sigilo: [["#1A1915", "#0B0A08"], ["#4B483F", "#3B3932"], ["#23211C", "#2F2D27"]],
};

/**
 * El icono de la app dibujado en vector: un solo símbolo, grande y de frente, en oliva sobre negro. Esquinas del
 * iPhone (size * 0.2237) y sombra suave; igual que `AppIconMark` en la app nativa.
 */
export const AppIconMark = ({ size = 64, className, theme = "autopilot" }: { size?: number; className?: string; theme?: keyof typeof ICON_THEMES }) => {
  const id = useId().replace(/:/g, "");
  const [tile, light, shade] = ICON_THEMES[theme];
  return (
    <svg
      viewBox="0 0 1024 1024"
      width={size}
      height={size}
      aria-hidden="true"
      className={cn("shrink-0 select-none shadow-[0_10px_24px_-8px_rgba(0,0,0,0.8)]", className)}
      style={{ width: size, height: size, borderRadius: size * 0.2237 }}
    >
      <defs>
        <linearGradient id={`${id}t`} x1="0" y1="0" x2="0" y2="1"><stop offset="0" stopColor={tile[0]} /><stop offset="1" stopColor={tile[1]} /></linearGradient>
        <linearGradient id={`${id}u`} gradientUnits="userSpaceOnUse" x1="0" y1="230" x2="0" y2="806"><stop offset="0" stopColor={light[0]} /><stop offset="1" stopColor={light[1]} /></linearGradient>
        <linearGradient id={`${id}d`} gradientUnits="userSpaceOnUse" x1="450" y1="230" x2="560" y2="806"><stop offset="0" stopColor={shade[0]} /><stop offset="1" stopColor={shade[1]} /></linearGradient>
      </defs>
      <rect width="1024" height="1024" fill={`url(#${id}t)`} />
      <g transform="translate(55.3 49) scale(0.892)" strokeWidth="28" strokeLinejoin="round">
        <path d={ICON_BOWL} fill={`url(#${id}u)`} stroke={`url(#${id}u)`} />
        <path d={ICON_DOWN} fill={`url(#${id}d)`} stroke={`url(#${id}d)`} />
        <path d={ICON_UP} fill={`url(#${id}u)`} stroke={`url(#${id}u)`} />
      </g>
    </svg>
  );
};
