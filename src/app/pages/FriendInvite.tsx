import { useState } from "react";
import { useNavigate, useParams } from "react-router-dom";
import { toast } from "sonner";
import { Button } from "@/shared/components/ui/button";
import { BrandMark } from "@/shared/components/ui/brand-mark";
import { Spinner } from "@/shared/components/ui/spinner";
import { useAuth } from "@/shared/contexts/AuthContext";
import { hapticTap } from "@/shared/lib/native";
import { addFriend, cleanFriendCode, savePendingFriend } from "@/shared/lib/friendCode";

/** El enlace de invitar (`/amigo/CÓDIGO`): con sesión añade al amigo; sin ella, se guarda y se añade al entrar. */
export default function FriendInvite() {
  const code = cleanFriendCode(useParams().code ?? "");
  const { user, loading } = useAuth();
  const navigate = useNavigate();
  const [busy, setBusy] = useState(false);

  const accept = async () => {
    void hapticTap();
    setBusy(true);
    const result = await addFriend(code);
    setBusy(false);
    if (result === "added") { toast.success("Ya entrenáis juntos."); navigate("/dashboard"); }
    else toast.error(result === "missing" ? "Ese código no existe o es el tuyo." : "No se pudo añadir. Inténtalo de nuevo.");
  };
  const go = (path: string) => { void hapticTap(); savePendingFriend(code); navigate(path); };

  return (
    <main className="flex min-h-dvh flex-col items-center justify-center bg-background px-6 text-center">
      <BrandMark size={52} label="Autopilot" />
      <h1 className="mt-8 type-large-title">Te invitan a entrenar</h1>
      <p className="mt-3 max-w-[34ch] type-body text-muted-foreground">Veréis quién entrena más cada semana y el nivel de cada músculo. Nunca vuestros kilos ni ejercicios.</p>
      <p className="mt-6 rounded-[16px] bg-secondary px-5 py-3 font-mono text-[24px] font-bold tracking-wide">#{code}</p>
      <div className="mt-8 flex w-full max-w-[340px] flex-col gap-3">
        {loading ? <Spinner size="lg" className="mx-auto" /> : user ? (
          <Button size="lg" disabled={busy || !code} onClick={() => void accept()}>Añadir amigo</Button>
        ) : (
          <>
            <Button size="lg" onClick={() => go("/onboarding")}>Empezar gratis</Button>
            <Button size="lg" variant="secondary" onClick={() => go("/login")}>Ya tengo cuenta</Button>
          </>
        )}
      </div>
    </main>
  );
}
