import { Link } from "react-router-dom";

/** Los botones de la web: tinta para la acción, contorno para la secundaria. */
export const pillGold = "inline-flex h-12 items-center justify-center gap-2 rounded-chip bg-primary px-7 text-[16px] font-semibold text-primary-foreground transition-opacity hover:opacity-90 active:opacity-75";
export const pillLine = "inline-flex h-12 items-center justify-center gap-2 rounded-chip border border-foreground/35 px-7 text-[16px] font-semibold text-foreground transition-colors hover:bg-foreground/5 active:opacity-75";

/** Dudas que frenan el registro, con las mismas respuestas que /preguntas-frecuentes. */
export function LandingFaq({ faqs }: { faqs: { q: string; a: string }[] }) {
  if (!faqs.length) return null;
  return <section aria-labelledby="faq-t" className="px-6 pb-20 sm:pb-28 lg:px-10">
    <div className="mx-auto max-w-[1160px]">
      <h2 id="faq-t" className="text-[clamp(38px,5vw,64px)] font-semibold leading-[1.04] tracking-[-0.035em]">Sin letra pequeña.</h2>
      <div className="mt-12 divide-y divide-border border-y border-border">
        {faqs.map((f) => <details key={f.q} className="group py-6">
          <summary className="flex cursor-pointer list-none items-center justify-between gap-4 text-[19px] font-semibold tracking-[-0.01em] [&::-webkit-details-marker]:hidden">{f.q}<span aria-hidden="true" className="text-[24px] font-normal text-foreground/60 transition-transform duration-300 group-open:rotate-45">+</span></summary>
          <p className="mt-3 max-w-[640px] text-[17px] leading-[1.5] text-muted-foreground">{f.a}</p>
        </details>)}
      </div>
      <p className="mt-6"><Link to="/preguntas-frecuentes" className="inline-flex min-h-11 items-center gap-1 text-[17px] font-medium text-primary transition-opacity hover:opacity-80">Ver todas las preguntas</Link></p>
    </div>
  </section>;
}
