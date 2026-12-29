import { useNavigate, Navigate, Link } from "react-router-dom";
import { useAuth } from "@/shared/contexts/AuthContext";
import { Helmet } from "react-helmet-async";
import { hapticTap } from "@/shared/lib/native";
import Mascot from "@/app/components/dashboard/Mascot";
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
          <p className="relative mb-3.5 rounded-card bg-card px-[18px] py-3 type-title2 before:absolute before:-bottom-[7px] before:left-1/2 before:h-[18px] before:w-[18px] before:-translate-x-1/2 before:rotate-45 before:rounded-[3px] before:bg-card"><span className="relative">¡Ey! ¿Entrenamos?</span></p>
          <Mascot name="pantera-alto" className="h-[min(44vh,360px)] w-[300px]" />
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
