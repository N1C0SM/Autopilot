import { AppLink } from "@/shared/ui/AppLink";
import { Link, Navigate, useLocation, useNavigate } from "react-router-dom";
import { lazy, Suspense, useEffect, useRef, useState } from "react";
import { Helmet } from "react-helmet-async";
import { Button } from "@/shared/components/ui/button";
import PublicLayout from "@/web/components/PublicLayout";
import { track } from "@/shared/lib/analytics";
import { type PlanKey } from "@/shared/config/tiers";
import { usePlanAvailability } from "@/shared/lib/planCatalog";
import { LANDING_META, landingDescription, landingFaqs } from "@/shared/lib/publicCopy";
import { LandingFaq } from "@/web/components/LandingSections";
import { RefHero, RefPlans, RefFounder, RefFinal } from "@/web/components/LandingReference";
import LandingFeatures from "@/web/components/LandingFeatures";
import { hapticTap } from "@/shared/lib/native";
import { Spinner } from "@/shared/components/ui/spinner";

const ProductPreview = lazy(() => import("@/web/components/ProductPreview"));

const legacySections: Record<string, string> = {
  "#pricing": "/planes", "#planes": "/planes", "#ver-app": "/como-funciona#demo",
  "#como-funciona": "/como-funciona", "#equipo": "/equipo", "#faq": "/preguntas-frecuentes",
};

export default function Index() {
  const { hash, search } = useLocation();
  const navigate = useNavigate();
  const pricingRef = useRef<HTMLElement>(null);
  const plans = usePlanAvailability();
  const publicPlans = plans;
  const faqs = landingFaqs(publicPlans);
  const destination = legacySections[hash];
  useEffect(() => { if (!destination) track("landing_view"); }, [destination]);
  useEffect(() => {
    const el = pricingRef.current;
    if (!el || typeof IntersectionObserver === "undefined") return;
    const io = new IntersectionObserver(([e]) => { if (e.isIntersecting) { track("pricing_view", { source: "landing" }); io.disconnect(); } }, { threshold: 0.3 });
    io.observe(el);
    return () => io.disconnect();
  }, [destination]);
  const heroCtaRef = useRef<HTMLDivElement>(null);
  const [showSticky, setShowSticky] = useState(false);
  const finalCtaRef = useRef<HTMLDivElement>(null);
  const [finalVisible, setFinalVisible] = useState(false);
  // La CTA fija tapa las vistas de la app y los botones propios de estas secciones.
  const [stickySuppressedInView, setStickySuppressedInView] = useState(false);
  useEffect(() => {
    if (typeof IntersectionObserver === "undefined") return;
    const targets = ["demo", "guias", "funciones"].map((id) => document.getElementById(id)).filter(Boolean) as HTMLElement[];
    if (!targets.length) return;
    const visible = new Set<Element>();
    const io = new IntersectionObserver((entries) => {
      for (const entry of entries) {
        if (entry.isIntersecting) visible.add(entry.target);
        else visible.delete(entry.target);
      }
      setStickySuppressedInView(visible.size > 0);
    }, { rootMargin: "-15% 0px -15% 0px" });
    targets.forEach((target) => io.observe(target));
    return () => io.disconnect();
  }, [destination]);
  useEffect(() => {
    const el = finalCtaRef.current;
    if (!el || typeof IntersectionObserver === "undefined") return;
    const io = new IntersectionObserver(([e]) => setFinalVisible(e.isIntersecting));
    io.observe(el);
    return () => io.disconnect();
  }, [destination]);
  useEffect(() => {
    const el = heroCtaRef.current;
    if (!el || typeof IntersectionObserver === "undefined") return;
    const io = new IntersectionObserver(([e]) => setShowSticky(!e.isIntersecting && e.boundingClientRect.top < 0));
    io.observe(el);
    return () => io.disconnect();
  }, [destination]);
  const selectPlan = (plan: PlanKey) => {
    track("plan_select", { plan, source: "landing" });
    navigate(plan === "free" ? "/onboarding" : `/signup?plan=${plan}`);
  };
  if (destination) {
    const [pathname, anchor] = destination.split("#");
    return <Navigate replace to={{ pathname, search, hash: anchor ? `#${anchor}` : "" }} />;
  }
  return <PublicLayout title={LANDING_META.title} description={landingDescription(publicPlans)}>

    <Helmet>
<script type="application/ld+json">{JSON.stringify({
          "@context": "https://schema.org",
          "@type": "Service",
          name: "Autopilot",
          serviceType: "Tracker de entrenamiento híbrido para gimnasio y calistenia",
          provider: { "@type": "Organization", name: "Autopilot", url: "https://autopilotplan.com/" },
          areaServed: { "@type": "Country", name: "España" },
          offers: publicPlans.plans.map((p) => ({
            "@type": "Offer",
            name: p.name,
            price: String(p.price),
            priceCurrency: "EUR",
            availability: p.accepting ? "https://schema.org/InStock" : "https://schema.org/OutOfStock",
            url: "https://autopilotplan.com/planes",
          })),
        })}</script>
<script type="application/ld+json">{JSON.stringify({
          "@context": "https://schema.org",
          "@type": "Organization",
          name: "Autopilot",
          url: "https://autopilotplan.com/",
          description: "Tracker de entrenamiento híbrido para registrar series y seguir el progreso.",
          founder: { "@type": "Person", name: "Nicolás San Marcos" },
          logo: "https://autopilotplan.com/pwa-512.png",
          areaServed: { "@type": "Country", name: "España" },
          address: { "@type": "PostalAddress", addressCountry: "ES" },
          availableLanguage: ["es"],
          contactPoint: [{ "@type": "ContactPoint", contactType: "Atención al cliente", availableLanguage: ["es"], areaServed: "ES" }],
        })}</script>
<script type="application/ld+json">{JSON.stringify({
          "@context": "https://schema.org",
          "@type": "WebSite",
          name: "Autopilot",
          url: "https://autopilotplan.com/",
          inLanguage: "es-ES",
        })}</script>
    </Helmet>
    <RefHero ctaRef={heroCtaRef} />
    <div id="demo" className="scroll-mt-20">
      <Suspense fallback={<div className="flex min-h-[32rem] items-center justify-center"><Spinner size="lg" label="Cargando demo" /></div>}>
        <ProductPreview onPlans={() => navigate("/planes")} onFree={() => navigate("/onboarding")} />
      </Suspense>
    </div>
    {/* Muestras de producto con datos de ejemplo, sin acceso a cuentas reales. */}
    <LandingFeatures />
    <RefFounder />
    <RefPlans onSelect={selectPlan} innerRef={pricingRef} />
    <div id="faq" className="scroll-mt-20"><LandingFaq faqs={faqs.slice(0, 3)} /></div>
    <RefFinal innerRef={finalCtaRef} />

    {/* CTA fija en móvil cuando el quiz del hero ya no se ve */}
    {showSticky && !finalVisible && !stickySuppressedInView && <div className="fixed inset-x-0 bottom-0 z-40 bg-background/90 px-4 pb-[max(env(safe-area-inset-bottom),12px)] pt-3 backdrop-blur sm:hidden animate-in slide-in-from-bottom-full duration-300">
      <Button variant="hero" size="lg" asChild className="w-full"><AppLink to="/onboarding" onClick={() => { void hapticTap(); track("cta_click", { cta: "free_signup", source: "sticky" }); }}>Empezar gratis</AppLink></Button>
    </div>}
  </PublicLayout>;
}
