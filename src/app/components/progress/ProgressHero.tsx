import { Button } from "@/shared/components/ui/button";
import { sessionFigure } from "@/app/components/session/SessionCover";
import { hapticTap } from "@/shared/lib/native";

interface Props {
  eyebrow: string;
  title: string;
  message: string;
  action?: { label: string; onClick: () => void };
}

/**
 * Portada de una sección vacía de Progreso (Fuerza, Físico y Récords): titular,
 * la figura sobre beige, una línea y una acción. Es `progressHero` de la app nativa.
 */
export function ProgressHero({ eyebrow, title, message, action }: Props) {
  const titleId = `progress-hero-${eyebrow.toLowerCase().replace(/\s+/g, "-")}`;
  return (
    <section aria-labelledby={titleId} className="surface-card">
      <div className="p-5">
        <div aria-hidden="true" className="tone-beige cover-light mb-4 flex h-[190px] items-center justify-center rounded-[14px] p-3"><img src={sessionFigure(["Press banca"]) ?? undefined} alt="" decoding="async" className="cover-figure h-full object-contain" /></div>
        <h2 id={titleId} className="mb-2 type-title2">{title}</h2>
        <p className="type-subhead text-muted-foreground">{message}</p>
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
