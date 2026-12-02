import { Home, Dumbbell, Apple, Sparkles } from "lucide-react";
import { useEffect, useState } from "react";
import { PhoneAppBar, PhoneFrame, PhoneHome, PhoneTabBar } from "@/web/components/PublicPhone";
import { usePlanAvailability } from "@/shared/lib/planCatalog";
import { supabase } from "@/shared/integrations/supabase/client";

/** Founder photo, or their initial when it is missing or fails to load. */
function OwnerAvatar({ photo, initial }: { photo: string | null; initial: string }) {
  const [failed, setFailed] = useState(false);
  return photo && !failed ? <img src={photo} alt="" loading="lazy" decoding="async" onError={() => setFailed(true)} className="h-full w-full object-cover" /> : <>{initial}</>;
}

/**
 * Static picture of the app's "Hoy" screen for the landing hero. Name and photo come from
 * Ajustes (get_founder_public), the
 * same source the interactive demo uses, so both mockups always show the same identity.
 */
export default function PublicHeroPhone() {
  const plans = usePlanAvailability();
  const [owner, setOwner] = useState<{ name: string; photo: string | null }>({ name: "Nicolás", photo: null });
  useEffect(() => {
    let alive = true;
    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    (supabase.rpc as any)("get_founder_public").then(({ data }: { data: { name: string | null; avatar_url: string | null }[] | null }) => {
      const row = data?.[0];
      if (alive && row) setOwner({ name: row.name?.trim() || "Nicolás", photo: row.avatar_url || null });
    });
    return () => { alive = false; };
  }, []);
  const ownerFirst = owner.name.split(" ")[0];
  const ownerInitial = ownerFirst.charAt(0).toUpperCase();

  return (
    <div role="img" aria-label="Pantalla de Autopilot con el entrenamiento del día" className="relative mx-auto w-full max-w-[22rem] select-none">
      <PhoneFrame screenClassName="h-[44rem]">
        <PhoneAppBar avatar={<OwnerAvatar photo={owner.photo} initial={ownerInitial} />} />
        <div className="flex-1 overflow-hidden px-4 pb-24 pt-3">
          <PhoneHome plans={plans} compact />
        </div>
        <PhoneTabBar tabs={[{ key: "home", label: "Hoy", icon: Home }, { key: "training", label: "Entrenar", icon: Dumbbell }, { key: "nutrition", label: "Nutrición", icon: Apple }, { key: "progress", label: "Progreso", icon: Sparkles }]} active="home" onSelect={() => undefined} disabled />
      </PhoneFrame>
      <p className="mt-3 text-center type-footnote text-muted-foreground">Vista de ejemplo · datos de entrenamiento simulados</p>
    </div>
  );
}
