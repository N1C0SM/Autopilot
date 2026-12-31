import type { ReactNode } from "react";

/** Cabecera común de las páginas públicas: titular grande y una entradilla, a la izquierda como en el inicio. */
export default function PageHero({ title, accent, children }: { title: string; accent?: string; children?: ReactNode }) {
  return <header className="mx-auto max-w-[1240px] px-6 pb-12 pt-14 sm:pb-16 sm:pt-24 lg:px-10">
    <h1 className="max-w-[16ch] text-[clamp(42px,6.4vw,84px)] font-semibold leading-[1] tracking-[-0.045em] text-balance">{accent ? `${title} ${accent}` : title}</h1>
    {children && <div className="mt-5 max-w-[36rem] text-[19px] leading-[1.45] text-muted-foreground sm:text-[21px]">{children}</div>}
  </header>;
}
