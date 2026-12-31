import PageHero from "@/web/components/PageHero";
import { AppleFeatures, AppleFigures, AppleHighlights, CoverCta } from "@/web/components/AppleLanding";
import { lazy, Suspense, useEffect, useState } from "react";
import { Link, useNavigate } from "react-router-dom";
import { ChevronDown } from "lucide-react";
import { Helmet } from "react-helmet-async";
import PublicLayout from "@/web/components/PublicLayout";
import { Spinner } from "@/shared/components/ui/spinner";
import { Accordion, AccordionContent, AccordionItem, AccordionTrigger } from "@/shared/components/ui/accordion";
import { publicFaqs, publicPageMeta } from "@/shared/lib/publicCopy";
import { usePlanAvailability } from "@/shared/lib/planCatalog";
import { track } from "@/shared/lib/analytics";
import { supabase } from "@/shared/integrations/supabase/client";
import type { PlanKey } from "@/shared/config/tiers";

const PricingTiers = lazy(() => import("@/web/components/PricingTiers"));
const ComparisonTable = lazy(() => import("@/web/components/ComparisonTable"));
const PlanDifferences = lazy(() => import("@/web/components/PlanDifferences"));
const TrainersSection = lazy(() => import("@/web/components/TrainersSection"));
type Page = keyof ReturnType<typeof publicPageMeta>;

function TeamTestimonials() {
  const [items, setItems] = useState<Array<{ name: string; result: string; text: string }>>([]);
  useEffect(() => {
    let active = true;
    void supabase.from("site_testimonials").select("name, result, text").eq("visible", true).order("sort_order").limit(3)
      .then(({ data }) => { if (active) setItems(data || []); });
    return () => { active = false; };
  }, []);
  if (!items.length) return null;
  return <section className="mx-auto max-w-[1240px] px-6 pb-20 lg:px-10"><div className="max-w-3xl"><h2 className="mb-6 type-display-sm">Lo que cuentan quienes entrenan</h2>
    {items.map((item, index) => <blockquote key={`${item.name}-${index}`} className="sep-t py-5"><p className="type-title3 font-medium">“{item.text}”</p><footer className="mt-2 type-footnote text-muted-foreground">{item.name} · {item.result}</footer></blockquote>)}
  </div></section>;
}

function ExplainerVideo() {
  const [video, setVideo] = useState({ url: "", poster: "" });
  useEffect(() => {
    let active = true;
    void supabase.rpc("get_public_settings").then(({ data }) => {
      const row = Array.isArray(data) ? data[0] : data;
      if (active && row) setVideo({ url: row.hero_video_url || "", poster: row.hero_video_poster_url || "" });
    });
    return () => { active = false; };
  }, []);
  if (!video.url) return null;
  return <div className="mx-auto max-w-[1240px] px-6 pb-20 lg:px-10"><video src={video.url} poster={video.poster || undefined} controls playsInline preload="metadata" aria-label="Presentación de Autopilot" className="aspect-video w-full rounded-card bg-card" /></div>;
}

const kicker = "type-title3";

/** Los tres pasos de verdad para empezar, en orden. */
function Steps({ plus, plusName }: { plus: boolean; plusName: string }) {
  const steps = [
    ["Cuéntanos tu objetivo", "Tu nivel, el material que tienes y los días que puedes entrenar. O una foto, y te proponemos por dónde empezar."],
    ["Tienes tu rutina", `Sale hecha al terminar las preguntas y la cambias cuando quieras.${plus ? ` Con ${plusName} se añaden tus comidas y la carga de cada día.` : ""}`],
    ["Entrenas y queda apuntado", "Marcas cada serie y Autopilot guarda el peso, las repeticiones y tus mejores marcas."],
  ];
  return <section aria-label="Tres pasos para empezar" className="mx-auto max-w-[1240px] px-6 pb-20 sm:pb-28 lg:px-10">
    <ol className="grid gap-x-10 gap-y-8 md:grid-cols-3">
      {steps.map(([name, text], i) => <li key={name} className="border-t border-border pt-5">
        <p className="text-[17px] font-semibold tabular-nums text-muted-foreground">{i + 1}</p>
        <h2 className="mt-2 text-[24px] font-semibold leading-tight tracking-[-0.02em]">{name}</h2>
        <p className="mt-2 text-[17px] leading-[1.45] text-muted-foreground">{text}</p>
      </li>)}
    </ol>
  </section>;
}

const FAQ_GROUPS: Array<{ t: string; test: RegExp }> = [
  { t: "Cuenta y suscripción", test: /prueba|cancelar|tarjeta|diferencia|incluye|plan |cobra|demo/i },
  { t: "Nutrición y escáner", test: /análisis|nutrici|scan|foto/i },
];

export default function PublicInfo({ page }: { page: Page }) {
  const navigate = useNavigate();
  const plans = usePlanAvailability();
  const info = publicPageMeta(plans)[page];
  const faqs = page === "faq" ? publicFaqs(plans) : [];
  useEffect(() => { if (page === "plans") track("pricing_view", { source: "plans_page" }); }, [page]);
  const selectPlan = (plan: PlanKey) => {
    track("plan_select", { plan, source: "plans_page" });
    navigate(plan === "free" ? "/onboarding" : `/signup?plan=${plan}`);
  };
  return <PublicLayout title={info.title} description={info.description}>
    <PageHero title={info.title}>{info.description}</PageHero>
    <Suspense fallback={<div className="flex justify-center py-16"><Spinner size="lg" /></div>}>
      {page === "plans" && <section className="mx-auto max-w-[1240px] px-6 pb-20 lg:px-10" aria-label="Elige tu plan">
        <PricingTiers onSelect={selectPlan} />
        <Suspense fallback={<div className="h-32" aria-hidden="true" />}>
          <PlanDifferences />
        </Suspense>
        {plans.coach && <details className="group mt-8 rounded-media bg-card px-4"><summary className="flex min-h-12 list-none items-center justify-between gap-3 py-3 type-body transition-opacity active:opacity-60 [&::-webkit-details-marker]:hidden">¿Qué tipo de ayuda necesito?<ChevronDown className="h-4 w-4 shrink-0 text-muted-foreground/60 transition-transform duration-200 ease-ios group-open:rotate-180" aria-hidden="true" /></summary><ComparisonTable /></details>}
        <p className="mx-auto mt-8 max-w-2xl text-center type-footnote text-muted-foreground">Los planes mensuales se renuevan automáticamente. Gestiona la cancelación desde Ajustes → Suscripción. <Link to="/preguntas-frecuentes" className="text-primary underline underline-offset-2">Resolver dudas</Link></p>
      </section>}
      {page === "how" && <>
        <Steps plus={plans.plus} plusName={plans.plusName} />
        <ExplainerVideo />
        <div id="demo" className="scroll-mt-16"><AppleFeatures /></div>
        <AppleFigures />
        <AppleHighlights />
      </>}
      {page === "team" && <><TrainersSection /><TeamTestimonials /></>}
      {page === "faq" && <section className="mx-auto max-w-[1240px] px-6 pb-20 lg:px-10" aria-label="Respuestas">
        <Helmet><script type="application/ld+json">{JSON.stringify({ "@context": "https://schema.org", "@type": "FAQPage", mainEntity: faqs.map(faq => ({ "@type": "Question", name: faq.q, acceptedAnswer: { "@type": "Answer", text: faq.a } })) })}</script></Helmet>
        <div className="max-w-3xl space-y-10">{[...FAQ_GROUPS.map((g) => g.t), "Entrenamiento híbrido"].map((title) => {
          const group = faqs.filter((f) => (FAQ_GROUPS.find((g) => g.test.test(f.q))?.t ?? "Entrenamiento híbrido") === title);
          if (!group.length) return null;
          return <div key={title}><h2 className={kicker}>{title}</h2>
            <Accordion type="single" collapsible className="mt-3 rounded-[22px] bg-card px-5 sm:px-8 [&>:last-child]:border-b-0">{group.map((faq) => <AccordionItem key={faq.q} value={faq.q}><AccordionTrigger className="min-h-14 text-left type-headline">{faq.q}</AccordionTrigger><AccordionContent>{faq.a}</AccordionContent></AccordionItem>)}</Accordion></div>;
        })}
          <p className="text-[15px] text-foreground/75">¿No está tu duda? Te responde directamente quien programa la app y entrena con ella.</p>
        </div>
      </section>}
    </Suspense>
    <CoverCta source={`page_${page}`} />
  </PublicLayout>;
}
