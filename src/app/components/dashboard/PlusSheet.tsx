import { useState } from "react";
import { hapticTap } from "@/shared/lib/native";
import { euro } from "@/shared/lib/planCatalogCore";
import { usePlanAvailability } from "@/shared/lib/planCatalog";
import { Button } from "@/shared/components/ui/button";
import ResponsiveSheet from "@/app/components/dashboard/ResponsiveSheet";
import PlusPerkList from "@/app/components/dashboard/PlusPerkList";

/** Plus en una hoja: qué añade, cuánto cuesta y un solo botón (`PlusView` en la app). */
export default function PlusSheet({ open, onOpenChange, onUpgrade }: { open: boolean; onOpenChange: (open: boolean) => void; onUpgrade: () => void | Promise<void> }) {
  const plans = usePlanAvailability();
  const [busy, setBusy] = useState(false);
  return (
    <ResponsiveSheet open={open} onOpenChange={onOpenChange} title={`Autopilot ${plans.plusName}`} description="Te dice qué comer y cuánto subir."
      footer={
        <div className="flex flex-col gap-2 text-center">
          <p className="type-subhead text-muted-foreground">7 días gratis, después {euro(plans.plusPrice)} al mes</p>
          <Button size="lg" className="w-full" disabled={busy} onClick={async () => { void hapticTap(); setBusy(true); try { await onUpgrade(); } finally { setBusy(false); } }}>
            {busy ? "Un momento…" : "Empezar prueba gratis"}
          </Button>
          <p className="type-footnote text-muted-foreground">Se pide tarjeta y no se cobra nada hasta el día 8. Se renueva cada mes hasta que lo canceles en Ajustes › Suscripción.</p>
        </div>
      }>
      <PlusPerkList />
    </ResponsiveSheet>
  );
}
