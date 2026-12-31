import { Navigate, useLocation, useNavigate } from "react-router-dom";
import { useEffect, useRef } from "react";
import { Helmet } from "react-helmet-async";
import PublicLayout from "@/web/components/PublicLayout";
import { track } from "@/shared/lib/analytics";
import { type PlanKey } from "@/shared/config/tiers";
import { usePlanAvailability } from "@/shared/lib/planCatalog";
import { LANDING_META, landingDescription, landingFaqs } from "@/shared/lib/publicCopy";
import { LandingFaq } from "@/web/components/LandingSections";
import { RefPlans } from "@/web/components/LandingReference";
import { AppleHero, AppleFeatures, AppleFigures, AppleHighlights, CoverCta } from "@/web/components/AppleLanding";


const legacySections: Record<string, string> = {
  "#pricing": "/planes", "#planes": "/planes", "#ver-app": "/como-funciona#demo",
  "#como-funciona": "/como-funciona", "#equipo": "/equipo", "#faq": "/preguntas-frecuentes",
};

export default function Index() {
  const { hash, search } = useLocation();
  const navigate = useNavigate();
  const pricingRef = useRef<HTMLElement>(null);
  const plans = usePlanAvailability();
  const publicPlans = {
    ...plans,
    coach: false,
    paidNames: plans.plus ? plans.plusName : "",
    plans: plans.plans.filter((plan) => plan.key !== "full"),
  };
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
          offers: publicPlans.plans.map((p) => ({ "@type": "Offer", name: p.name, price: String(p.price), priceCurrency: "EUR", url: "https://autopilotplan.com/planes" })),
        })}</script>
<script type="application/ld+json">{JSON.stringify({
          "@context": "https://schema.org",
          "@type": "Organization",
          name: "Autopilot",
          url: "https://autopilotplan.com/",
          description: "Tracker de entrenamiento híbrido para registrar series y seguir el progreso.",
          founder: { "@type": "Person", name: "Nicolás San Marcos" },
          logo: "https://autopilotplan.com/pwa-512.png?v=ap",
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
    {/* La serie que se marca, una tarde con la app, tus ejercicios, lo que calcula, planes, dudas y cierre. */}
    <AppleHero />
    <AppleFeatures />
    <AppleFigures />
    <AppleHighlights />
    <RefPlans onSelect={selectPlan} innerRef={pricingRef} />
    <div id="faq" className="scroll-mt-20"><LandingFaq faqs={faqs.slice(0, 3)} /></div>
    <CoverCta source="final" />
  </PublicLayout>;
}
