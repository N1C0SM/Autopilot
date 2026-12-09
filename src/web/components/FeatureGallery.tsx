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

  // Rejilla tipo bento de apple.com: las dos primeras grandes y el resto en tres columnas, sin huecos.
  const spans = cards.length === 5 ? [3, 3, 2, 2, 2] : cards.length === 4 ? [3, 3, 3, 3] : cards.length === 3 ? [2, 2, 2] : cards.map(() => 3);
  const SPAN: Record<number, string> = { 2: "lg:col-span-2", 3: "lg:col-span-3" };

  return <section aria-label="Descubre Autopilot" className="py-24 sm:py-36">
    <div className="mx-auto max-w-6xl px-5 pb-12 text-center sm:px-8"><h2 className="apple-title">Todo tu entreno, en un sitio.</h2></div>
    <div className="mx-auto grid max-w-6xl gap-4 px-5 sm:grid-cols-2 sm:px-8 lg:grid-cols-6">
    {cards.map(({ title, text, tag, photo, visual }, i) => <article key={title} className={`landing-depth-card group relative isolate flex flex-col justify-end overflow-hidden rounded-[28px] bg-card ${SPAN[spans[i]] ?? ""} ${spans[i] === 3 ? "min-h-[28rem]" : "min-h-[24rem]"}`}>
      {photo
        ? <img src={photo} alt="" loading="lazy" decoding="async" className="absolute inset-0 -z-10 h-full w-full object-cover object-[50%_35%] transition-transform duration-700 ease-out group-hover:scale-[1.035] motion-reduce:transform-none motion-reduce:transition-none" />
        : <div aria-hidden="true" className="absolute inset-x-0 top-0 -z-10 flex h-[65%] items-center justify-center p-6">{visual}</div>}
      <span aria-hidden="true" className="absolute inset-0 -z-10 bg-[linear-gradient(to_top,rgb(0_0_0/0.92)_0%,rgb(0_0_0/0.5)_35%,transparent_65%)]" />
      <div className="px-7 pb-7 sm:px-8 sm:pb-8">
        {tag && <p className="type-footnote font-semibold text-primary">{tag}</p>}
        <h3 className="mt-1 text-[26px] font-semibold leading-[1.15] tracking-[-0.02em] text-white">{title}</h3>
        <p className="mt-2 text-[17px] leading-[1.4] text-white/70">{text}</p>
      </div>
    </article>)}
    </div>
  </section>;
}
