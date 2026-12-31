import { useId } from "react";
import { cn } from "@/shared/lib/utils";

/** AP plegado: la A sube en luz, el palo que comparten las dos letras va en sombra y de él sale la P, en luz. El mismo que `FoldedA` en la app y los iconos (scripts/gen-icon.mjs). Se pinta en este orden: P, palo, A. */
export const ICON_UP = "M112 806L372 232H540L280 806Z";
export const ICON_DOWN = "M446 232H590V806H446Z";
export const ICON_BOWL = "M590 232H716C826 232 912 312 912 424S826 616 716 616H590V488H708C748 488 776 462 776 424S748 360 708 360H590Z";

/**
 * El icono de la app dibujado en vector: un solo símbolo, grande y de frente, en oliva sobre negro. Esquinas del
 * iPhone (size * 0.2237) y sombra suave; igual que `AppIconMark` en la app nativa.
 */
export const AppIconMark = ({ size = 64, className }: { size?: number; className?: string }) => {
  const id = useId().replace(/:/g, "");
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
        <linearGradient id={`${id}t`} x1="0" y1="0" x2="0" y2="1"><stop offset="0" stopColor="#1A1915" /><stop offset="1" stopColor="#0B0A08" /></linearGradient>
        <linearGradient id={`${id}u`} gradientUnits="userSpaceOnUse" x1="0" y1="230" x2="0" y2="806"><stop offset="0" stopColor="#C9D698" /><stop offset="1" stopColor="#AFBE78" /></linearGradient>
        <linearGradient id={`${id}d`} gradientUnits="userSpaceOnUse" x1="450" y1="230" x2="560" y2="806"><stop offset="0" stopColor="#566130" /><stop offset="1" stopColor="#8D9C59" /></linearGradient>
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
