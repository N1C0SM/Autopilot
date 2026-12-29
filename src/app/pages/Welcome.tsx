import { useNavigate, Navigate, Link } from "react-router-dom";
import { useAuth } from "@/shared/contexts/AuthContext";
import { Helmet } from "react-helmet-async";
import { hapticTap } from "@/shared/lib/native";
import PantherSays from "@/app/components/onboarding/PantherSays";
import { Button } from "@/shared/components/ui/button";
import { BrandMark } from "@/shared/components/ui/brand-mark";
import { Spinner } from "@/shared/components/ui/spinner";

const Welcome = () => {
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

  return (
    <div className="flex min-h-[100dvh] flex-col bg-background text-foreground" style={{ paddingTop: "var(--safe-top, 0px)", paddingBottom: "var(--safe-bottom, 0px)" }}>
      <Helmet><title>Autopilot</title></Helmet>
      {/* La pantera saluda, la promesa en una frase y dos botones (igual que en la app). */}
      <main className="mx-auto flex w-full max-w-[420px] flex-1 flex-col items-center px-6 pb-3 pt-5 text-center">
        <BrandMark size={44} />
        <div className="flex flex-1 flex-col items-center justify-end pt-4">
          <PantherSays panther="pantera-alto" title="¡Ey! ¿Entrenamos?" big heading={false} />
        </div>
        <h1 className="mt-5 type-large-title">
          Tu entrenamiento,<br />
          <span>en piloto automático.</span>
        </h1>
        <p className="mb-6 mt-2 type-body text-muted-foreground">Tu rutina, tus cargas y tu progreso, siempre al día.</p>
        <div className="flex w-full flex-col gap-2.5">
          <Button variant="hero" size="lg" className="w-full" onClick={() => { void hapticTap(); navigate("/onboarding"); }}>Crear mi rutina gratis</Button>
          <Button variant="secondary" size="lg" className="w-full" onClick={() => { void hapticTap(); navigate("/login"); }}>Ya tengo cuenta</Button>
        </div>
        <p className="mt-3 type-footnote text-muted-foreground">
          Al continuar aceptas los{" "}
          <Link to="/legal/terminos" className="text-foreground underline-offset-2 hover:underline">términos</Link>
          {" "}y la{" "}
          <Link to="/legal/privacidad" className="text-foreground underline-offset-2 hover:underline">política de privacidad</Link>.
        </p>
      </main>
    </div>
  );
};

export default Welcome;
