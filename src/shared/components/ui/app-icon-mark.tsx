import { useId } from "react";
import { cn } from "@/shared/lib/utils";

/** La A plegada: el trazo que sube, en luz, y el que baja, en sombra. La misma que `FoldedA` en la app y los iconos (scripts/gen-icon.mjs). */
export const ICON_UP = "M168 806L428 232H596L336 806Z";
export const ICON_DOWN = "M856 806L596 232H428L688 806Z";

/**
 * El icono de la app dibujado en vector: un solo símbolo, grande y de frente, en amarillo sobre negro. Esquinas del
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
        <linearGradient id={`${id}t`} x1="0" y1="0" x2="0" y2="1"><stop offset="0" stopColor="#17171A" /><stop offset="1" stopColor="#060607" /></linearGradient>
        <linearGradient id={`${id}u`} gradientUnits="userSpaceOnUse" x1="0" y1="230" x2="0" y2="806"><stop offset="0" stopColor="#FFD633" /><stop offset="1" stopColor="#FFC400" /></linearGradient>
        <linearGradient id={`${id}d`} gradientUnits="userSpaceOnUse" x1="500" y1="250" x2="770" y2="800"><stop offset="0" stopColor="#9A6A00" /><stop offset="1" stopColor="#E0A100" /></linearGradient>
      </defs>
      <rect width="1024" height="1024" fill={`url(#${id}t)`} />
      <g transform="translate(28.6 21.9) scale(0.944)" strokeWidth="28" strokeLinejoin="round">
        <path d={ICON_DOWN} fill={`url(#${id}d)`} stroke={`url(#${id}d)`} />
        <path d={ICON_UP} fill={`url(#${id}u)`} stroke={`url(#${id}u)`} />
      </g>
    </svg>
  );
};
