import { Button } from "@/shared/components/ui/button";
import { hapticTap } from "@/shared/lib/native";
import { OPEN_PLUS } from "@/shared/lib/plusWelcome";
import { SCAN_LIMIT, scanLimitTitle } from "@/shared/lib/scanLimit";
import poseFront from "@/shared/assets/pose-front.png";

/** El escáner, arriba en Cuerpo (`compactIntro` en la app); en Free, entre uno y otro, cuándo toca el siguiente. */
export default function ScanCard({ next, onScan, onCancel }: { next: Date | null; onScan?: () => void; onCancel?: () => void }) {
  return (
    <section aria-label="Escáner corporal" className="tone-beige cover-light flex items-center gap-2 overflow-hidden rounded-card p-5">
      <div className="min-w-0 flex-1">
        <h2 className="type-title2 text-balance">{next ? scanLimitTitle(next) : "Escáner corporal"}</h2>
        <p className="mt-1 type-subhead text-muted-foreground">{next ? SCAN_LIMIT.detail : "Dos fotos y menos de un minuto."}</p>
        {next
          ? <Button size="lg" className="mt-4 w-full" onClick={() => { void hapticTap(); window.dispatchEvent(new Event(OPEN_PLUS)); }}>{SCAN_LIMIT.button}</Button>
          : onScan && <Button size="lg" data-tour="scanStart" className="mt-4 w-full" onClick={() => { void hapticTap(); onScan(); }}>Escanear</Button>}
        {onCancel && <button type="button" onClick={onCancel} className="mt-1 min-h-11 w-full type-subhead font-semibold transition-opacity active:opacity-60">Volver</button>}
      </div>
      <span aria-hidden="true" className="h-[150px] w-[84px] shrink-0 bg-foreground/75" style={{ mask: `url(${poseFront}) center / contain no-repeat`, WebkitMask: `url(${poseFront}) center / contain no-repeat` }} />
    </section>
  );
}
