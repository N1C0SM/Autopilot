import { useNavigate, Navigate, Link } from "react-router-dom";
import { ArrowRight, Dumbbell, Sparkles, Utensils } from "lucide-react";
import { useAuth } from "@/shared/contexts/AuthContext";
import { Helmet } from "react-helmet-async";
import { hapticTap } from "@/shared/lib/native";
import { BRAND_PHOTOS, useBrandPhotos } from "@/shared/lib/brandPhotos";
import { BrandMark } from "@/shared/components/ui/brand-mark";
import { Spinner } from "@/shared/components/ui/spinner";

const Welcome = () => {
  useBrandPhotos(); // repinta las fotos de marca cuando llega su URL actual
  const navigate = useNavigate();
  const { user, loading } = useAuth();

  if (loading) {
    return (
      <div className="flex min-h-screen items-center justify-center bg-background">
        {/* La carga con el AP, nunca las aspas genéricas. */}
        <Spinner size="lg" />
      </div>
    );
  }

  if (user) return <Navigate to="/dashboard" replace />;

  const features = [
    { icon: Dumbbell, text: "Rutina adaptativa que sube las cargas cada semana" },
    { icon: Utensils, text: "Nutrición: macros y comidas del día" },
    { icon: Sparkles, text: "Todo en automático, tú solo apareces" },
  ];

  return (
    <div
      className="relative flex min-h-screen flex-col bg-background text-foreground"
      style={{ paddingTop: "var(--safe-top, 0px)", paddingBottom: "var(--safe-bottom, 0px)" }}
    >
      <Helmet><title>Autopilot</title></Helmet>

      <div aria-hidden="true" className="absolute inset-0 overflow-hidden bg-black">
        <img
          src={BRAND_PHOTOS.gym}
          alt=""
          className="h-full w-full object-cover object-[50%_25%]"
        />
        <div className="absolute inset-0 bg-gradient-to-b from-black/45 via-transparent to-black" />
        <div className="absolute inset-x-0 bottom-0 h-[68%] bg-gradient-to-t from-black via-black/85 to-transparent" />
        <div className="absolute inset-0 bg-[radial-gradient(ellipse_at_bottom,hsl(var(--primary)/0.08),transparent_60%)]" />
      </div>

      <main className="relative mx-auto flex w-full max-w-[420px] flex-1 flex-col justify-end px-6 pb-4">
        {/* Rediseño 12-2026: el monograma dorado y el antetítulo, como la bienvenida de la app nativa. */}
        <div className="mb-2 flex flex-col items-start gap-5">
          <BrandMark size={40} />
          <p className="type-kicker text-white/60">Entrenamiento adaptativo</p>
        </div>

        <h1 className="type-large-title [font-size:50px] text-white">
          Tu entrenamiento,<br />
          <span>en piloto automático.</span>
        </h1>

        <ul className="mt-[18px] grid grid-cols-1 gap-[10px] pb-8">
          {features.map(({ icon: Icon, text }) => (
            <li key={text} className="flex min-h-7 items-center gap-3">
              <span aria-hidden="true" className="h-[2px] w-3 shrink-0 bg-foreground/30" />
              <span className="sr-only"><Icon /></span>
              <p className="type-subhead text-white/75">{text}</p>
            </li>
          ))}
        </ul>

        <div className="flex flex-col gap-[10px]">
          <button
            type="button"
            onClick={() => { void hapticTap(); navigate("/onboarding"); }}
            className="btn-gold inline-flex h-12 w-full items-center justify-center gap-2 rounded-[10px] bg-primary type-headline text-primary-foreground transition-transform duration-150 active:scale-[0.98]"
          >
            Crear mi rutina gratis <ArrowRight className="h-4 w-4" aria-hidden="true" />
          </button>
          <button
            type="button"
            onClick={() => { void hapticTap(); navigate("/login"); }}
            className="inline-flex h-11 w-full items-center justify-center rounded-full type-subhead font-semibold text-primary transition-opacity active:opacity-75"
          >
            Ya tengo cuenta
          </button>
        </div>

        {/* Legible (AA) sobre la foto oscura: nada de gris al 30 %. */}
        <p className="mt-2 text-center type-footnote text-white/55">
          Al continuar aceptas los{" "}
          <Link to="/legal/terminos" className="text-white/80 underline-offset-2 hover:underline">términos</Link>
          {" "}y la{" "}
          <Link to="/legal/privacidad" className="text-white/80 underline-offset-2 hover:underline">política de privacidad</Link>.
        </p>
      </main>
    </div>
  );
};

export default Welcome;
