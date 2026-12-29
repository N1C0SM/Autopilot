import type { LucideIcon } from "lucide-react";
import { Button } from "@/shared/components/ui/button";
import { hapticTap } from "@/shared/lib/native";

export interface ProgressHeroPerk {
  icon: LucideIcon;
  text: string;
}

interface Props {
  eyebrow: string;
  title: string;
  message: string;
  /** Lo que tendrá la sección (solo funciones reales). */
  perks: ProgressHeroPerk[];
  action?: { label: string; onClick: () => void };
}

/**
 * Portada de una sección vacía de Progreso (Fuerza, Físico y Récords): titular,
 * lo que tendrá aquí y una acción, sin foto. Es `progressHero` de la app nativa.
 */
export function ProgressHero({ eyebrow, title, message, perks, action }: Props) {
  const titleId = `progress-hero-${eyebrow.toLowerCase().replace(/\s+/g, "-")}`;
  return (
    <section aria-labelledby={titleId} className="surface-card">
      <div className="p-5">
        <h2 id={titleId} className="mb-2 type-title2">{title}</h2>
        <p className="type-subhead text-muted-foreground">{message}</p>
        <ul className="mt-4 space-y-3">
          {perks.map(({ icon: Icon, text }) => (
            <li key={text} className="flex items-center gap-3 type-subhead">
              <Icon className="h-[21px] w-[21px] shrink-0 text-muted-foreground" strokeWidth={1.75} aria-hidden="true" />{text}
            </li>
          ))}
        </ul>
        {action && (
          <Button
            size="lg"
            className="mt-5 w-full"
            onClick={() => {
              void hapticTap();
              action.onClick();
            }}
          >
            {action.label}
          </Button>
        )}
      </div>
    </section>
  );
}
