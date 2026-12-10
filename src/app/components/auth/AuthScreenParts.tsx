import { useState, type ComponentType, type ReactNode } from "react";
import { BrandMark } from "@/shared/components/ui/brand-mark";
import { BRAND_PHOTOS } from "@/shared/lib/brandPhotos";
import { cn } from "@/shared/lib/utils";

/**
 * Piezas comunes de las pantallas de acceso (login, registro, recuperar y
 * restablecer contraseña), con la composición de la bienvenida: protagonista
 * arriba, campos en una lista agrupada y una sola acción dorada abajo.
 */

/** Logo de la app: el icono y la palabra AUTOPILOT debajo (igual en iPhone y Mac). */
export const AuthAppMark = ({ className }: { className?: string }) => (
  // Rediseño 12-2026: el monograma dorado, como el acceso de la app nativa.
  <div className={cn("flex flex-col items-start", className)}>
    <BrandMark size={44} />
  </div>
);

type IconComponent = ComponentType<{ className?: string; strokeWidth?: number | string }>;

/** Símbolo en squircle (recuperar, enviado, hecho): mismo tamaño que el icono de la app. */
export const AuthSymbol = ({ icon: Icon }: { icon: IconComponent }) => (
  <div className="flex h-12 w-12 items-center justify-start">
    <Icon className="h-9 w-9 text-primary" strokeWidth={1.5} />
  </div>
);

/** Imagen de contenido con respaldo compuesto si falta la URL o falla la carga. */
export const AuthImage = ({
  src,
  alt,
  className,
  fallback,
}: {
  src?: string | null;
  alt: string;
  className?: string;
  fallback: ReactNode;
}) => {
  const [failedSrc, setFailedSrc] = useState<string | null>(null);
  if (!src || failedSrc === src) return <>{fallback}</>;
  return <img src={src} alt={alt} className={className} loading="lazy" decoding="async" onError={() => setFailedSrc(src)} />;
};

/** Protagonista: símbolo, titular `type-title1` y una línea gris. Sin `kicker` cuando el símbolo ya es el logo. */
export const AuthHero = ({
  mark,
  title,
  description,
  kicker = true,
  kickerText = "Autopilot",
  photo = true,
  children,
}: {
  mark: ReactNode;
  title: ReactNode;
  description?: ReactNode;
  kicker?: boolean;
  kickerText?: string;
  photo?: boolean;
  children?: ReactNode;
}) => (
  // Rediseño 12-2026: a la izquierda, como la app nativa (monograma, antetítulo y titular condensado),
  // sobre la misma foto del gimnasio que la bienvenida, fundida en negro (profundidad, no decoración).
  <div className="relative isolate text-left">
    {photo ? (
      <div aria-hidden="true" className="pointer-events-none absolute -inset-x-6 -top-28 bottom-[-24px] -z-10 overflow-hidden">
        <img src={BRAND_PHOTOS.gym} alt="" className="h-full w-full object-cover object-[50%_28%] opacity-50" />
        <div className="absolute inset-0 bg-gradient-to-b from-background/75 via-background/35 to-background" />
        <div className="absolute inset-0 bg-gradient-to-r from-background/85 via-background/20 to-transparent" />
      </div>
    ) : null}
    {mark}
    {kicker ? <p className="mt-6 type-kicker text-muted-foreground">{kickerText}</p> : null}
    <h1 className={cn("type-large-title text-[44px] leading-[0.95] tracking-tight sm:text-[52px]", kicker ? "mt-1.5" : "mt-6")}>{title}</h1>
    {description ? (
      <p className="mt-3 max-w-[30ch] type-subhead leading-relaxed text-muted-foreground">{description}</p>
    ) : null}
    {children}
  </div>
);

/** Campos de un formulario en una lista agrupada, con hairlines entre filas. */
export const AuthFieldGroup = ({
  children,
  footer,
  className,
}: {
  children: ReactNode;
  footer?: ReactNode;
  className?: string;
}) => (
  <div className={className}>
    {/* Cada campo es una píldora, como en «¿Quién entrena?». */}
    <div className="flex flex-col gap-3">{children}</div>
    {footer}
  </div>
);

/** Una fila de la lista: icono gris opcional, etiqueta solo para lectores de pantalla, campo y control opcional. */
export const AuthFieldRow = ({
  label,
  htmlFor,
  icon: Icon,
  trailing,
  children,
}: {
  label: string;
  htmlFor: string;
  icon?: IconComponent;
  trailing?: ReactNode;
  children: ReactNode;
}) => (
  <div className="group/field rounded-[10px] border border-transparent bg-card pl-4 transition-colors duration-150 focus-within:border-primary/50">
    <label htmlFor={htmlFor} className="sr-only">
      {label}
    </label>
    <div className="flex min-h-14 items-center">
      {Icon ? (
        <Icon aria-hidden="true" strokeWidth={1.75} className="hidden" />
      ) : null}
      {children}
      {trailing}
    </div>
  </div>
);

/** Separador entre la acción dorada y las cuentas externas: hairline con antetítulo. */
export const AuthDivider = ({ label = "o continúa con" }: { label?: string }) => (
  <div className="flex items-center gap-3 py-1" role="separator" aria-label={label}>
    <span className="h-px flex-1 bg-border" />
    <span className="type-kicker text-muted-foreground">{label}</span>
    <span className="h-px flex-1 bg-border" />
  </div>
);

/** Texto bajo la lista: error en rojo (anunciado) o ayuda en gris. */
export const AuthFieldNote = ({
  id,
  tone = "muted",
  children,
}: {
  id?: string;
  tone?: "muted" | "error";
  children: ReactNode;
}) => (
  <p
    id={id}
    role={tone === "error" ? "alert" : undefined}
    className={cn("px-1 pt-2 type-footnote", tone === "error" ? "text-destructive" : "text-muted-foreground")}
  >
    {children}
  </p>
);

/** Aviso con el patrón de la bienvenida: icono dorado, título y descripción, sin caja. */
export const AuthNotice = ({
  icon,
  title,
  children,
  className,
}: {
  icon: ReactNode;
  title: ReactNode;
  children?: ReactNode;
  className?: string;
}) => (
  <div className={cn("flex items-start gap-4 text-left", className)}>
    <div className="flex w-10 shrink-0 justify-center pt-0.5 [&>svg]:h-7 [&>svg]:w-7 [&>svg]:text-primary">{icon}</div>
    <div className="min-w-0 flex-1">
      <p className="type-headline">{title}</p>
      {children ? <div className="mt-1 type-subhead text-muted-foreground">{children}</div> : null}
    </div>
  </div>
);
