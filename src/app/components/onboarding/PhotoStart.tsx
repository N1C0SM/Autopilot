import { useState } from "react";
import { Link } from "react-router-dom";
import { ChevronLeft } from "lucide-react";
import { Button } from "@/shared/components/ui/button";
import { Checkbox } from "@/shared/components/ui/checkbox";
import PantherSays from "@/app/components/onboarding/PantherSays";
import ScanAnalyzing from "@/app/components/scan/ScanAnalyzing";
import { ScanPhotoTile } from "@/app/components/scan/ScanUploadParts";
import { hapticNotify, hapticSelection, hapticTap } from "@/shared/lib/native";
import { PHOTO_COPY } from "@/shared/lib/onboardingSteps";
import { analyzePhoto, photoToDataUrl, savePhotoStart, type PhotoStart as Start } from "@/shared/lib/photoStart";
import { improvementList, scoreText, sentence } from "@/shared/lib/scanResultFormat";

/** Empezar con una foto: la pantera te mira, te dice por dónde empezar y sigue con las preguntas que faltan (`PhotoStartView` en la app). */
export default function PhotoStart({ onBack, onDone }: { onBack: () => void; onDone: (goal?: string) => void }) {
  const [photo, setPhoto] = useState<string | null>(null);
  const [accept, setAccept] = useState(false);
  const [busy, setBusy] = useState(false);
  const [result, setResult] = useState<Start["result"] | null>(null);
  const [error, setError] = useState<string | null>(null);

  const pick = async (file: File) => {
    setError(null);
    try { setPhoto(await photoToDataUrl(file)); } catch { setError(PHOTO_COPY.missingPhoto); }
  };
  const analyze = async () => {
    if (!photo) { setError(PHOTO_COPY.missingPhoto); return; }
    if (!accept) { setError(PHOTO_COPY.missingConsent); return; }
    setBusy(true); setError(null);
    try {
      const found = await analyzePhoto(photo);
      savePhotoStart({ photo, result: found });
      void hapticNotify("success");
      setResult(found);
    } catch {
      void hapticNotify("error");
      setError(PHOTO_COPY.error);
    } finally { setBusy(false); }
  };
  const top = result ? improvementList(result).slice(0, 3) : [];

  return (
    <div className="flex min-h-[100dvh] flex-col bg-background text-foreground" style={{ paddingTop: "var(--safe-top, 0px)" }}>
      <header className="mx-auto flex h-14 w-full max-w-xl items-center pl-2">
        {!busy && <button type="button" aria-label="Atrás" onClick={() => { void hapticTap(); onBack(); }} className="flex h-11 w-11 items-center justify-center rounded-full active:opacity-60"><ChevronLeft className="h-6 w-6" strokeWidth={2.5} /></button>}
      </header>
      <main className="mx-auto flex w-full max-w-xl flex-1 flex-col gap-6 px-4 pb-6 pt-3">
        {busy ? <ScanAnalyzing photo={photo} stage="analyzing" /> : result ? (
          <>
            <PantherSays panther="pantera-anima" title={PHOTO_COPY.doneTitle} detail={PHOTO_COPY.doneDetail} />
            <section className="surface-card p-5" aria-label="Tu físico">
              <div className="flex gap-8">
                {[["Tu físico", result.physique], ["Tu potencial", result.potential]].map(([label, value]) => (
                  <p key={String(label)}><span className="block type-subhead text-muted-foreground">{label}</span><span className="type-large-title tabular-nums">{scoreText(value as number)}</span></p>
                ))}
              </div>
              {top.length > 0 && (
                <div className="sep-t mt-4 pt-4">
                  <h2 className="type-headline">Por dónde empezamos</h2>
                  <ol className="mt-2 space-y-2">{top.map((item, i) => <li key={item.label} className="flex gap-3 type-body"><span className="w-4 shrink-0 tabular-nums text-muted-foreground">{i + 1}</span>{sentence(item.label)}</li>)}</ol>
                </div>
              )}
            </section>
          </>
        ) : (
          <>
            <PantherSays panther="pantera-explica" title={PHOTO_COPY.title} detail={PHOTO_COPY.detail} />
            <div className="mx-auto w-full max-w-[260px]">
              <ScanPhotoTile title="Foto de delante" hint="Cuerpo completo" image={photo} onFile={(file) => void pick(file)} />
            </div>
            <label className="flex min-h-[44px] items-start gap-3 px-1 type-footnote text-muted-foreground">
              <Checkbox checked={accept} onCheckedChange={(v) => { void hapticSelection(); setAccept(v === true); setError(null); }} className="mt-0.5" />
              <span>{PHOTO_COPY.consent} <Link to="/legal/privacidad" className="text-foreground underline underline-offset-2">Privacidad</Link></span>
            </label>
          </>
        )}
      </main>
      {!busy && (
        <footer className="sticky bottom-0 bg-background" style={{ paddingBottom: "var(--safe-bottom, 0px)" }}>
          <div className="mx-auto w-full max-w-xl px-4 py-3">
            {error && <p role="alert" className="mb-2 text-center type-footnote text-destructive">{error}</p>}
            {result
              ? <Button variant="hero" size="lg" className="w-full" onClick={() => { void hapticTap(); onDone(result.inferred_goal); }}>{PHOTO_COPY.next}</Button>
              : <>
                <Button variant="hero" size="lg" className="w-full" onClick={() => void analyze()}>{PHOTO_COPY.action}</Button>
                <Button variant="plain" className="mt-1 w-full" onClick={() => { void hapticTap(); onDone(); }}>{PHOTO_COPY.skip}</Button>
              </>}
          </div>
        </footer>
      )}
    </div>
  );
}
