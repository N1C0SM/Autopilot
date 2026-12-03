import { BRAND_PHOTOS, useBrandPhotos } from "@/shared/lib/brandPhotos";
import { useState } from "react";
import { useNavigate } from "react-router-dom";
import { Camera, FileText, ChevronLeft, ChevronRight } from "lucide-react";
import { motion } from "framer-motion";
import PageHead from "@/web/components/PageHead";
import { track } from "@/shared/lib/analytics";
import { hapticTap } from "@/shared/lib/native";

/**
 * Pantalla de elección ANTES del onboarding
 * El usuario elige entre:
 * 1. Hacer el scan (análisis de físico con IA)
 * 2. Continuar con onboarding tradicional
 */
export default function OnboardingChoice() {
  useBrandPhotos(); // repinta las fotos de marca cuando llega su URL actual
  const navigate = useNavigate();
  const [hoveredOption, setHoveredOption] = useState<"scan" | "form" | null>(null);

  const handleScan = () => {
    void hapticTap();
    track("onboarding_choice_selected", { choice: "scan" });
    // Redirigir al scan
    navigate("/scan");
  };

  const handleForm = () => {
    void hapticTap();
    track("onboarding_choice_selected", { choice: "form" });
    // Redirigir al onboarding tradicional
    navigate("/onboarding");
  };

  const goBack = () => {
    void hapticTap();
    if (window.history.length > 1) navigate(-1);
    else navigate("/");
  };

  return (
    <>
      <PageHead
        title="Elige cómo empezar"
        description="Análisis con IA o formulario tradicional"
        path="/onboarding-choice"
      />
      
      <div className="flex min-h-screen flex-col">
        <header className="app-chrome pt-safe">
          <div className="flex h-14 w-full items-center px-4">
            <button
              type="button"
              onClick={goBack}
              className="inline-flex h-11 items-center gap-0.5 pl-0.5 pr-2 text-primary transition-opacity active:opacity-60"
            >
              <ChevronLeft className="h-[22px] w-[22px]" strokeWidth={2.5} aria-hidden="true" />
              <span className="type-body">Atrás</span>
            </button>
          </div>
        </header>
        <div className="flex flex-1 flex-col items-center justify-center px-5 pb-[calc(env(safe-area-inset-bottom)+2rem)] pt-6">
        <div className="w-full max-w-md md:max-w-2xl">
          <motion.div
            initial={{ opacity: 0, y: 12 }}
            animate={{ opacity: 1, y: 0 }}
            transition={{ duration: 0.4 }}
            className="mb-8"
          >
            <p className="mb-1 type-kicker text-muted-foreground">Paso 1 · Empezar</p>
            <h1 className="type-large-title [font-size:44px] md:[font-size:56px]">¿Cómo creamos tu plan?</h1>
            <p className="mt-2 type-body text-muted-foreground">
              Las dos opciones terminan en tu rutina. Elige la que te resulte más cómoda.
            </p>
          </motion.div>

          <div className="grid gap-3 md:grid-cols-2 md:gap-4">
            {([
              {
                key: "form" as const,
                onClick: handleForm,
                icon: FileText,
                title: "Responder preguntas",
                desc: "Objetivo, días disponibles y material.",
                time: "≈ 1 min",
                points: ["Sin fotos", "Lo más rápido"],
                badge: "Recomendado",
                photo: BRAND_PHOTOS.dumbbells,
              },
              {
                key: "scan" as const,
                onClick: handleScan,
                icon: Camera,
                title: "Escanear mi físico",
                desc: "Sube fotos y la IA estima tu punto de partida.",
                time: "≈ 3 min",
                points: ["Estimación orientativa", "Necesita fotos"],
                badge: null,
                photo: BRAND_PHOTOS.gym,
              },
            ]).map((o, i) => {
              const Icon = o.icon;
              const active = hoveredOption === o.key;
              return (
                <motion.button
                  key={o.key}
                  type="button"
                  onClick={o.onClick}
                  onMouseEnter={() => setHoveredOption(o.key)}
                  onMouseLeave={() => setHoveredOption(null)}
                  initial={{ opacity: 0, y: 16 }}
                  animate={{ opacity: 1, y: 0 }}
                  transition={{ duration: 0.4, delay: 0.08 + i * 0.08 }}
                  whileTap={{ scale: 0.98 }}
                  className={`group relative flex min-h-[220px] w-full flex-col justify-end overflow-hidden rounded-card bg-card text-left transition-[box-shadow] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-primary ${active ? "shadow-[0_0_0_2px_hsl(var(--primary)/0.6)]" : ""}`}
                >
                  {/* Rediseño 12-2026: como la tarjeta de la sesión de Hoy (foto a sangre, antetítulo y titular condensado). */}
                  <div aria-hidden="true" className="absolute inset-0">
                    <img src={o.photo} alt="" decoding="async" className="h-full w-full object-cover object-[50%_30%] transition-transform duration-500 group-hover:scale-[1.03]" />
                    <span className="absolute inset-0 bg-gradient-to-t from-black via-black/70 to-black/10" />
                  </div>
                  <div className="relative flex w-full items-end gap-3 p-5">
                    <div className="min-w-0 flex-1">
                      <p className="type-kicker text-primary">{o.badge ? `${o.badge} · ${o.time}` : o.time}</p>
                      <h2 className="mt-1 font-figure text-[30px] font-extrabold uppercase leading-none text-white">{o.title}</h2>
                      <p className="mt-2 type-subhead text-white/75">{o.desc}</p>
                      <p className="mt-1.5 type-footnote text-white/50">{o.points.join(" · ")}</p>
                    </div>
                    <Icon className="mb-1 h-5 w-5 shrink-0 text-white/60" aria-hidden="true" />
                    <ChevronRight className="mb-1 h-5 w-5 shrink-0 text-white/60 transition-transform group-hover:translate-x-0.5" aria-hidden="true" />
                  </div>
                </motion.button>
              );
            })}
          </div>

          <p className="mt-6 text-center type-footnote text-muted-foreground">
            Puedes hacer el scan más adelante desde tu panel.
          </p>
        </div>
      </div>
      </div>
    </>
  );
}
