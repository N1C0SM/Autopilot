import * as React from "react";
import { cn } from "@/shared/lib/utils";

const SIZE = { sm: 16, md: 20, lg: 28 } as const;

export interface SpinnerProps extends Omit<React.HTMLAttributes<HTMLSpanElement>, "children"> {
  size?: keyof typeof SIZE;
  /** Texto accesible. */
  label?: string;
}

/**
 * Indicador de actividad como el del sistema (`ProgressView` en la app): ocho trazos que se apagan en rueda.
 * Sin la marca. Hereda el color del texto; por defecto, gris secundario.
 */
const Spinner = ({ size = "md", label = "Cargando", className, style, ...props }: SpinnerProps) => (
  <span
    role="status"
    aria-label={label}
    className={cn("inline-flex shrink-0 items-center justify-center text-muted-foreground", className)}
    style={{ width: SIZE[size], height: SIZE[size], ...style }}
    {...props}
  >
    <svg viewBox="0 0 24 24" className="h-full w-full animate-[spin_0.8s_steps(8)_infinite]" aria-hidden="true">
      {Array.from({ length: 8 }, (_, i) => (
        <rect key={i} x="10.9" y="1.5" width="2.2" height="6" rx="1.1" fill="currentColor" opacity={0.2 + (i / 7) * 0.8} transform={`rotate(${i * 45} 12 12)`} />
      ))}
    </svg>
  </span>
);

export { Spinner };
