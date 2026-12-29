/**
 * Iconos de la barra de pestañas, dibujados como los SF Symbols que usa la app
 * (`house`, `dumbbell`, `fork.knife`, `cellularbars`):
 * trazo fino y redondeado, sin dibujos de juguete.
 */
type IconProps = { className?: string; strokeWidth?: number | string };

const base = (strokeWidth: number | string = 1.6) => ({
  viewBox: "0 0 24 24",
  fill: "none",
  stroke: "currentColor",
  strokeWidth,
  strokeLinecap: "round" as const,
  strokeLinejoin: "round" as const,
  "aria-hidden": true,
});

/** Casa, como `house`. */
export const TodayIcon = ({ className, strokeWidth }: IconProps) => (
  <svg className={className} {...base(strokeWidth ?? 1.9)}><path d="M3.8 10.6L12 3.8l8.2 6.8M5.9 9v10.2a1 1 0 0 0 1 1h10.2a1 1 0 0 0 1-1V9" /></svg>
);
export const TodayIconFill = ({ className }: IconProps) => (
  <svg className={className} viewBox="0 0 24 24" fill="currentColor" aria-hidden><path d="M11.2 3a1.2 1.2 0 0 1 1.6 0l8.6 7.3a.9.9 0 0 1-1.1 1.4l-.7-.5v8a1.6 1.6 0 0 1-1.6 1.6h-3.6v-5.4a.8.8 0 0 0-.8-.8h-3.2a.8.8 0 0 0-.8.8v5.4H6a1.6 1.6 0 0 1-1.6-1.6v-8l-.7.5a.9.9 0 0 1-1.1-1.4z" /></svg>
);

/** Mancuerna horizontal, como `dumbbell`. */
export const StrengthIcon = ({ className }: IconProps) => (
  <svg className={className} viewBox="0 0 24 24" fill="currentColor" aria-hidden>
    <rect x="0.8" y="9.3" width="2.4" height="5.4" rx="1.2" /><rect x="3.8" y="5.4" width="3.4" height="13.2" rx="1.7" />
    <rect x="16.8" y="5.4" width="3.4" height="13.2" rx="1.7" /><rect x="20.8" y="9.3" width="2.4" height="5.4" rx="1.2" />
    <rect x="7" y="10.7" width="10" height="2.6" rx="1.3" />
  </svg>
);
export const StrengthIconFill = StrengthIcon;

/** Tenedor y cuchillo, como `fork.knife`. */
export const NutritionIcon = ({ className }: IconProps) => (
  <svg className={className} viewBox="0 0 24 24" fill="currentColor" aria-hidden>
    <path d="M5.2 2.6a.8.8 0 0 1 1.6 0v5.2h.9V2.6a.8.8 0 0 1 1.6 0v5.2h.9V2.6a.8.8 0 0 1 1.6 0v6a3 3 0 0 1-2.4 2.95v9.65a1.15 1.15 0 0 1-2.3 0v-9.65A3 3 0 0 1 5.2 8.6z" />
    <path d="M17.3 2.4c.7 0 1.2.5 1.2 1.2v17.6a1.15 1.15 0 0 1-2.3 0V14h-1.1a1 1 0 0 1-1-1.05c.2-4.5.8-10.55 3.2-10.55z" />
  </svg>
);
export const NutritionIconFill = NutritionIcon;

/** Barras ascendentes, como `cellularbars`. */
export const ProgressIcon = ({ className }: IconProps) => (
  <svg className={className} viewBox="0 0 24 24" fill="currentColor" aria-hidden>
    <rect x="3" y="14.5" width="3.2" height="6.5" rx="1.6" /><rect x="8" y="10.5" width="3.2" height="10.5" rx="1.6" />
    <rect x="13" y="6.5" width="3.2" height="14.5" rx="1.6" /><rect x="18" y="2.5" width="3.2" height="18.5" rx="1.6" />
  </svg>
);
export const ProgressIconFill = ProgressIcon;
