import { useNavigate } from "react-router-dom";
import { ChevronLeft, ChevronRight } from "lucide-react";
import { motion } from "framer-motion";
import { sessionFigure } from "@/app/components/session/SessionCover";
import poseFront from "@/shared/assets/pose-front.png";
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
  const navigate = useNavigate();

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
            <h1 className="type-large-title md:[font-size:36px]">¿Cómo creamos tu plan?</h1>
            <p className="mt-2 type-body text-muted-foreground">
              Las dos opciones terminan en tu rutina. Elige la que te resulte más cómoda.
            </p>
          </motion.div>

          <div className="grid gap-3 md:grid-cols-2 md:gap-4">
            {([
              {
                key: "form" as const,
                onClick: handleForm,
                title: "Responder preguntas",
                desc: "Objetivo, días disponibles y material.",
                time: "≈ 1 min",
                badge: "Recomendado",
                image: sessionFigure(["Press banca"]),
              },
              {
                key: "scan" as const,
                onClick: handleScan,
                title: "Escanear mi físico",
                desc: "Sube fotos y la IA estima tu punto de partida.",
                time: "≈ 3 min",
                badge: null,
                image: null,
              },
            ]).map((o, i) => (
              // La misma portada que las sesiones (`SessionCover`): superficie de la app, texto y dibujo.
              <motion.button
                key={o.key}
                type="button"
                onClick={o.onClick}
                initial={{ opacity: 0, y: 16 }}
                animate={{ opacity: 1, y: 0 }}
                transition={{ duration: 0.4, delay: 0.08 + i * 0.08 }}
                whileTap={{ scale: 0.98 }}
                className="surface-card flex min-h-[150px] w-full items-center gap-2 rounded-sheet p-5 text-left focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
              >
                <span className="min-w-0 flex-1">
                  <span className="block type-title3">{o.title}</span>
                  <span className="mt-1 block type-subhead text-muted-foreground">{o.desc}</span>
                  <span className="mt-3 block type-footnote text-muted-foreground">{[o.badge, o.time].filter(Boolean).join(" · ")}</span>
                </span>
                {o.image ? <img src={o.image} alt="" decoding="async" className="h-[116px] w-[112px] shrink-0 object-contain dark:brightness-[1.35]" />
                  : <span aria-hidden="true" className="h-[116px] w-[112px] shrink-0 bg-foreground/25" style={{ mask: `url(${poseFront}) center / contain no-repeat`, WebkitMask: `url(${poseFront}) center / contain no-repeat` }} />}
                <ChevronRight className="h-4 w-4 shrink-0 text-muted-foreground/60" aria-hidden="true" />
              </motion.button>
            ))}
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
