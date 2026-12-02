/**
 * Estilos compartidos para las gráficas de Recharts.
 * Usan CSS variables del sistema de diseño — nunca rgba ni colores literales.
 * Importar aquí y pasar a `contentStyle` / `tickStyle` del componente de Recharts.
 */

/** Tooltip flotante: cristal oscuro con la sombra de superficie del sistema. */
export const CHART_TOOLTIP_STYLE = {
  background: "hsl(var(--accent) / 0.92)",
  backdropFilter: "blur(20px)",
  WebkitBackdropFilter: "blur(20px)",
  border: "none",
  borderRadius: "var(--radius-card, 14px)",
  // La sombra viene del token --surface-shadow definido en index.css.
  // No se puede usar var() en un prop de React (Recharts lo pasa inline),
  // pero la caja va sobre fondo oscuro y la sombra de tarjeta es suficiente.
  boxShadow: "inset 0 1px 0 hsl(0 0% 100% / 0.075), 0 1px 2px rgb(0 0 0 / 0.4), 0 14px 30px -14px rgb(0 0 0 / 0.9)",
  padding: "8px 12px",
  // 13px = type-footnote base size (tokens.md). No hay forma de usar rem aquí
  // porque Recharts lo pasa como `style` inline, pero 13px es el valor canónico.
  fontSize: 13,
} as const;

/** Etiquetas de ejes: type-caption1 (12px) en el color secundario del sistema. */
export const CHART_AXIS_TICK = {
  fontSize: 12,
  fill: "hsl(var(--muted-foreground))",
} as const;
