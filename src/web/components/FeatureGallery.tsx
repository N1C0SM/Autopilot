import type { ReactNode } from "react";
import { usePlanAvailability } from "@/shared/lib/planCatalog";
import { usePublicBooks } from "@/shared/hooks/usePublicBooks";
import { BRAND_PHOTOS, useBrandPhotos } from "@/shared/lib/brandPhotos";
import BookCover from "@/web/components/BookCover";

type Card = { title: string; text: string; tag?: string; photo?: string; visual?: ReactNode };

// Fotos reales de ejercicios de la biblioteca de la app (las mismas que usa la demo).
const PHOTOS = {
  get squat() { return BRAND_PHOTOS.home; },
  get row() { return BRAND_PHOTOS.dumbbells; },
  get press() { return BRAND_PHOTOS.gym; },
  meal: BRAND_PHOTOS.meal,
};

/** Galería editorial en flujo normal: imágenes reales, copy claro y relieve al pasar el ratón. */
export default function FeatureGallery() {
  useBrandPhotos(); // repinta las fotos de marca cuando llega su URL actual
  const plans = usePlanAvailability();
  const books = usePublicBooks();
  const pack = books?.find((b) => b.is_pack) ?? books?.[0];
  // La portada real del pack, la misma que en el escaparate de guías.
  const guide = pack ? <div className="w-[52%] -rotate-3 shadow-[0_30px_60px_-20px_rgba(0,0,0,0.7)]"><BookCover title={pack.title} src={pack.cover} /></div> : undefined;
  // Solo funciones que existen; las de pago dicen en qué plan están.
  const paid = plans.campaign ? undefined : plans.plus ? `En ${plans.plusName}` : null;
  const cards: Card[] = [
    { title: "Entrena con lo que tienes.", text: "La rutina tiene en cuenta tu objetivo, nivel, días y material.", photo: PHOTOS.squat },
    { title: "Cada serie queda guardada.", text: "Consulta el peso y las repeticiones de sesiones anteriores.", photo: PHOTOS.row },
    ...(paid !== null ? [
      { title: "Decide la próxima carga.", text: "La propuesta de progresión usa lo que has registrado.", tag: paid, photo: PHOTOS.press },
      { title: "Entrenamiento y nutrición.", text: "Consulta tus calorías y macros del día.", tag: paid, photo: PHOTOS.meal },
    ] : []),
    ...(guide ? [{ title: "Guías para profundizar.", text: "Fuerza, calistenia, nutrición y periodización.", visual: guide }] : []),
  ];

  return <section aria-label="Descubre Autopilot" className="py-20 sm:py-28">
    <div className="mx-auto max-w-6xl px-5 pb-8 sm:px-8"><p className="type-kicker text-muted-foreground">La experiencia</p><h2 className="mt-2 type-display text-[clamp(34px,4.8vw,58px)] tracking-tight">Todo tu entreno, en un sitio.</h2></div>
    <div className="mx-auto grid max-w-6xl gap-5 px-5 sm:grid-cols-2 sm:px-8 lg:grid-cols-3">
    {cards.map(({ title, text, tag, photo, visual }) => <article key={title} className="landing-depth-card group flex min-h-[22rem] flex-col overflow-hidden rounded-sheet bg-card">
      {photo ? <div className="h-[13rem] shrink-0 overflow-hidden bg-secondary"><img src={photo} alt="" loading="lazy" decoding="async" className="h-full w-full object-cover object-[50%_35%] transition-transform duration-500 group-hover:scale-[1.035] motion-reduce:transform-none motion-reduce:transition-none" /></div> : <div aria-hidden="true" className="flex h-[13rem] shrink-0 items-center justify-center overflow-hidden bg-secondary p-5">{visual}</div>}
      <div className="flex min-h-0 flex-1 flex-col justify-center px-6 py-5 md:px-7">
        {tag && <p className="type-footnote font-semibold text-muted-foreground">{tag}</p>}
        <h3 className="mt-1 type-title2 tracking-tight">{title}</h3>
        <p className="mt-2 type-subhead text-muted-foreground">{text}</p>
      </div>
    </article>)}
    </div>
  </section>;
}
