import type { ComponentType } from "react";
import { cn } from "@/shared/lib/utils";

type IconType = ComponentType<{ className?: string; strokeWidth?: number | string }>;

const SIZES = {
  sm: { box: "h-8 w-8 rounded-full", icon: "h-4 w-4" },
  md: { box: "h-10 w-10 rounded-full", icon: "h-[18px] w-[18px]" },
  lg: { box: "h-16 w-16 rounded-full", icon: "h-7 w-7" },
} as const;

/** Icono sobre un círculo neutro (`IconTile` y `RoundIcon` en la app). */
export function IconTile({
  icon: Icon,
  size = "sm",
  tone = "primary",
  className,
}: {
  icon: IconType;
  size?: keyof typeof SIZES;
  tone?: "primary" | "success" | "destructive" | "muted";
  className?: string;
}) {
  const s = SIZES[size];
  return (
    <span
      aria-hidden="true"
      className={cn(
        "flex shrink-0 items-center justify-center",
        s.box,
        // Los iconos que decoran van en el color del texto sobre un círculo neutro (como en la app); color, solo en avisos.
        tone === "primary" && "bg-secondary text-foreground",
        tone === "success" && "bg-secondary text-success",
        tone === "destructive" && "bg-destructive/15 text-destructive",
        tone === "muted" && "bg-secondary text-muted-foreground",
        className,
      )}
    >
      <Icon className={s.icon} strokeWidth={2.25} />
    </span>
  );
}
