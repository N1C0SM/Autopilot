import { useEffect, useState } from "react";
import * as Dialog from "@radix-ui/react-dialog";
import { Lock, LockOpen } from "lucide-react";
import ComicBurst from "@/app/components/dashboard/ComicBurst";
import Mascot from "@/app/components/dashboard/Mascot";
import PlusPerkList from "@/app/components/dashboard/PlusPerkList";
import { PLUS_TABS } from "@/app/components/mobile/MobileTabBar";
import { Button } from "@/shared/components/ui/button";
import { celebratePersonalRecord } from "@/shared/lib/confetti";
import { hapticNotify, hapticTap } from "@/shared/lib/native";
import { PLUS_WELCOME } from "@/shared/lib/plusWelcome";

/**
 * Bienvenida a Plus (`PlusWelcome` en la app): el candado se abre, la pantera y la tortuga chocan la mano, Nutrición
 * entra en tu barra y aparece lo que has desbloqueado. Oscura en los dos modos; con «reducir movimiento», de una vez.
 */
export default function PlusWelcome({ onNutrition, onClose }: { onNutrition: () => void; onClose: () => void }) {
  // 0 candado · 1 abierto · 2 mascotas y titular · 3 Nutrición en la barra y ventajas.
  const [step, setStep] = useState(() => (window.matchMedia?.("(prefers-reduced-motion: reduce)").matches ? 3 : 0));
  useEffect(() => {
    if (step >= 3) return;
    const timer = window.setTimeout(() => {
      if (step === 0) { void hapticNotify("success"); void celebratePersonalRecord(); }
      if (step === 2) void hapticTap();
      setStep(step + 1);
    }, [850, 550, 750][step]);
    return () => window.clearTimeout(timer);
  }, [step]);

  return (
    <Dialog.Root open onOpenChange={(open) => { if (!open) onClose(); }}>
      <Dialog.Portal>
        <Dialog.Content aria-describedby={undefined} onOpenAutoFocus={(e) => { e.preventDefault(); (e.currentTarget as HTMLElement | null)?.focus(); }} className="on-dark fixed inset-0 z-[70] overflow-y-auto bg-background text-foreground outline-none animate-in fade-in duration-300">
          <div aria-hidden className={`comic-rays pointer-events-none fixed inset-x-0 top-0 h-[60dvh] transition-opacity duration-500 ${step >= 1 ? "opacity-100" : "opacity-0"}`} />
          {step >= 2 && <ComicBurst className="top-[115px]" />}
          <div className="relative mx-auto flex min-h-full w-full max-w-[480px] flex-col items-center justify-center gap-[18px] px-5 pb-[calc(var(--safe-bottom)+12px)] pt-[calc(var(--safe-top)+20px)] text-center">
            <div className="flex h-[190px] items-center justify-center">
              {step >= 2 ? <Mascot name="choca" className="h-[190px]" /> : (
                <span aria-hidden className="relative flex h-[104px] w-[104px] items-center justify-center">
                  <svg viewBox="0 0 104 104" className="absolute inset-0 -rotate-90">
                    <circle cx="52" cy="52" r="49" fill="none" strokeWidth="5" className="stroke-foreground/10" />
                    <circle cx="52" cy="52" r="49" fill="none" strokeWidth="5" strokeLinecap="round" pathLength={1} className="unlock-ring stroke-primary" />
                  </svg>
                  <span className={`absolute inset-2.5 rounded-full bg-primary transition-all duration-300 ${step >= 1 ? "scale-100 opacity-100" : "scale-50 opacity-0"}`} />
                  {step >= 1 ? <LockOpen className="relative h-9 w-9 text-primary-foreground" /> : <Lock className="relative h-9 w-9" />}
                </span>
              )}
            </div>
            <div className={`space-y-1.5 transition-all duration-500 ${step >= 2 ? "opacity-100" : "translate-y-3.5 opacity-0"}`}>
              <Dialog.Title className="type-figure text-[28px]">{PLUS_WELCOME.title}</Dialog.Title>
              <p className="type-body text-muted-foreground">{PLUS_WELCOME.menuNote}</p>
            </div>
            {/* Tu barra: Nutrición entra en su sitio, entre Entreno y Progreso. */}
            <div aria-hidden className={`flex rounded-full bg-card p-1.5 transition-opacity duration-500 ${step >= 2 ? "opacity-100" : "opacity-0"}`}>
              {PLUS_TABS.map(({ key, label, icon: Icon }) => {
                const isNew = key === "nutrition";
                return (
                  <span key={key} className={`flex h-[50px] flex-col items-center justify-center gap-1 overflow-hidden rounded-full text-[10px] font-semibold transition-all duration-500 ease-[cubic-bezier(0.34,1.56,0.64,1)] ${isNew ? `bg-primary/15 text-primary ${step >= 3 ? "w-[60px] scale-100 opacity-100" : "w-0 scale-0 opacity-0"}` : "w-[60px] text-foreground/55"}`}>
                    <Icon className="h-[22px] w-[22px]" strokeWidth={1.8} />{label}
                  </span>
                );
              })}
            </div>
            {step >= 3 ? <PlusPerkList delay={300} /> : <div className="h-[260px]" />}
            <div className={`w-full space-y-1 transition-opacity delay-700 duration-500 ${step >= 3 ? "opacity-100" : "pointer-events-none opacity-0"}`}>
              <Button variant="hero" size="lg" className="w-full" onClick={() => { void hapticTap(); onNutrition(); }}>Ver Nutrición</Button>
              <button type="button" onClick={onClose} className="min-h-11 w-full type-subhead font-semibold text-muted-foreground transition-opacity active:opacity-60">Ahora no</button>
            </div>
          </div>
        </Dialog.Content>
      </Dialog.Portal>
    </Dialog.Root>
  );
}
