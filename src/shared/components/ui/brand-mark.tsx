import { ICON_BOWL, ICON_DOWN, ICON_UP } from "@/shared/components/ui/app-icon-mark";
import { cn } from "@/shared/lib/utils";

/**
 * El símbolo de Autopilot (31-12-2026): AP plegado. La A y la P en luz y el palo que comparten en sombra, todo en
 * el color del texto. Mismos puntos que el icono (`ICON_UP`/`ICON_DOWN`), `FoldedA` y `BrandShape` en la app.
 */
export const BRAND_VIEWBOX = { x: 98, y: 218, width: 828, height: 602 } as const;
/** Negro que oscurece el trazo en sombra: así se ve igual en claro y en oscuro. */
export const BRAND_SHADE = 0.34;

/**
 * Firma de Autopilot. Es el logo y la marca de agua. Una sola por vista (.claude/design/marca.md). `size` es el ancho;
 * el alto sale de su proporción. Hereda el color del texto; con `beat` el segundo trazo late (y queda quieto con
 * «reducir movimiento»).
 */
export function BrandMark({ size = 24, beat = false, className, label }: {
  size?: number;
  beat?: boolean;
  className?: string;
  label?: string;
}) {
  const { x, y, width, height } = BRAND_VIEWBOX;
  return (
    <svg
      viewBox={`${x} ${y} ${width} ${height}`}
      width={size}
      height={Math.round((size * height) / width)}
      role={label ? "img" : undefined}
      aria-label={label}
      aria-hidden={label ? undefined : true}
      className={cn("shrink-0 text-[hsl(var(--brand))]", className)}
    >
            <g fill="currentColor" stroke="currentColor" strokeWidth={28} strokeLinejoin="round">
        <path d={ICON_BOWL} />
        <g className={cn(beat && "origin-center motion-safe:animate-brand-beat")} style={{ transformBox: "fill-box" }}>
          <path d={ICON_DOWN} />
          <path d={ICON_DOWN} fill="#000" stroke="#000" opacity={BRAND_SHADE} />
        </g>
        <path d={ICON_UP} />
      </g>
    </svg>
  );
}
