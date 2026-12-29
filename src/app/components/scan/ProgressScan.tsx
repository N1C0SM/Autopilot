import { useEffect, useRef, useState } from "react";
import { AnimatePresence, motion, useReducedMotion } from "framer-motion";
import { ArrowRight, Copy, Lock, PersonStanding } from "lucide-react";
import { useNavigate } from "react-router-dom";
import { supabase } from "@/shared/integrations/supabase/client";
import { useAuth } from "@/shared/contexts/AuthContext";
import { Button } from "@/shared/components/ui/button";
import poseFront from "@/shared/assets/pose-front.png";
import { compressImage, toBrowserFriendlyImage } from "@/shared/lib/imageCompression";
import { matchPhoto } from "@/shared/lib/photoPrint";
import { signedUrlsWithExpiry } from "@/shared/lib/storageSign";
import { toLocalDateString } from "@/shared/lib/localDates";
import { recordAcquisitionEvent } from "@/shared/lib/acquisition";
import { hapticNotify, hapticTap } from "@/shared/lib/native";
import { scanErrorMessage } from "@/shared/lib/scanErrors";
import { applyScanPlan, canApplyScanToPlan, hasScanInferences, scanPriorities, type ScanApplyResult, scanMacroTargets, type ScanProfile } from "@/shared/lib/scanApply";
import { SCAN_REVEAL_MS, type ScanStage } from "@/shared/lib/scanLoading";
import { SCAN_GOAL_LABELS, type ScanResultData } from "@/shared/lib/scanResultFormat";
import { usePlanAvailability } from "@/shared/lib/planCatalog";
import ScanApplyPlanCard from "./ScanApplyPlanCard";
import ScanAnalyzing from "./ScanAnalyzing";
import ScanResultView from "./ScanResultView";
import { ScanShareButton } from "./ScanShareCard";
import {
  ScanErrorNotice, ScanHeader, ScanObjectivePicker, ScanPhotoTile, ScanPrivacyNote, ScanTips, type ObjectivePreset,
} from "./ScanUploadParts";

/**
 * Progreso → Scan con cuenta: calcado de la app (`ScanView.swift`), que es la referencia.
 * Mismas piezas y en el mismo orden: portada, fotos de delante y de atrás, «Tu físico
 * objetivo», «Cómo tomar las fotos» y «Analizar mi físico»; la misma espera por pasos y el mismo
 * resultado (con el detalle de Plus y «Compartir resumen»). El scan público de la landing
 * (`pages/Scan.tsx`) sigue siendo el embudo para visitantes.
 */

export type ScanResult = ScanResultData;

/** Portada del escáner: los mismos tres motivos que `intro` en la app. */
const INTRO = [
  [PersonStanding, "Tu físico, en una nota", "Masa muscular, grasa estimada y qué mejorar."],
  [Copy, "Tu cambio, foto a foto", "Compara este escáner con los anteriores."],
  [Lock, "Solo para ti", "Tus fotos son privadas y las borras cuando quieras."],
] as const;

// HEIC pasa a JPEG y la foto se reduce a 1600 px, como en la app: el servidor reconoce la
// misma foto venga del dispositivo que venga (mismo resultado).
const toDataUrl = async (input: File) => {
  const file = await compressImage(await toBrowserFriendlyImage(input), { maxDimension: 1600, quality: 0.85 });
  return new Promise<string>((resolve, reject) => {
    const r = new FileReader();
    r.onload = () => resolve(r.result as string);
    r.onerror = reject;
    r.readAsDataURL(file);
  });
};

export default function ProgressScan({ onScanned, onPlanApplied }: { onScanned?: () => void; onPlanApplied?: () => void }) {
  const { user } = useAuth();
  const navigate = useNavigate();
  const plans = usePlanAvailability();
  const reduceMotion = useReducedMotion();
  const [started, setStarted] = useState(false);
  const [front, setFront] = useState<string | null>(null);
  const [back, setBack] = useState<string | null>(null);
  const [preparing, setPreparing] = useState(0);
  // Físico objetivo, igual que el Scan público y la app: referencias del admin o foto propia.
  const [presets, setPresets] = useState<ObjectivePreset[]>([]);
  const [objective, setObjective] = useState<string | null>(null);
  const [presetId, setPresetId] = useState<string | null>(null);
  const [bio, setBio] = useState<{ height?: number; weight?: number; age?: number; gender?: string }>({});
  const [stage, setStage] = useState<ScanStage | null>(null);
  const [result, setResult] = useState<ScanResult | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [warning, setWarning] = useState<string | null>(null);
  /** La foto ya estaba en tus escáneres: se dice, sin alarma. */
  const [notice, setNotice] = useState<string | null>(null);
  const [canApplyPlan, setCanApplyPlan] = useState(false);
  const [scanOnboarding, setScanOnboarding] = useState<ScanProfile | null>(null);
  const [applyState, setApplyState] = useState<"idle" | "applying" | "done" | "sent" | "nochanges" | "error">("idle");
  const [applyMessage, setApplyMessage] = useState("");
  const lastApply = useRef<ScanApplyResult | null>(null);

  useEffect(() => {
    if (!user) return;
    let active = true;
    void Promise.all([
      supabase.from("profiles").select("payment_status, subscription_tier, subscription_status, subscription_end, stripe_payment_id")
        .eq("user_id", user.id).maybeSingle(),
      supabase.rpc("has_role", { _user_id: user.id, _role: "admin" }),
      supabase.from("onboarding").select("goal, specific_goal, weight, nutrition_preferences, allergies").eq("user_id", user.id).maybeSingle(),
    ]).then(([profile, role, onboarding]) => {
      if (!active) return;
      setCanApplyPlan(canApplyScanToPlan(profile.data, Boolean(role.data)));
      setScanOnboarding(onboarding.data ?? null);
    }).catch(() => {
      if (active) setCanApplyPlan(false);
    });
    return () => { active = false; };
  }, [user]);

  useEffect(() => {
    void supabase.from("goal_physiques").select("id, name, image_url").order("sort_order", { ascending: true })
      .then(({ data }) => setPresets(((data ?? []) as ObjectivePreset[]).filter((p) => /^https?:/i.test(p.image_url ?? ""))));
  }, []);

  useEffect(() => {
    if (!user) return;
    void supabase.from("onboarding").select("height, weight, age, goal, sex").eq("user_id", user.id).maybeSingle()
      .then(({ data }) => {
        if (!data) return;
        setBio({
          height: data.height ? Number(data.height) : undefined,
          weight: data.weight ? Number(data.weight) : undefined,
          age: data.age ? Math.trunc(Number(data.age)) : undefined,
          gender: data.sex || undefined,
        });
        // Sin objetivo conocido se deja vacío y la tarjeta dice «Sin definir».
      });
  }, [user]);

  const pick = async (file: File, isFront: boolean) => {
    const set = isFront ? setFront : setBack;
    // La foto se ve al momento; la reducida que se envía la sustituye en cuanto está.
    const preview = /hei[cf]/i.test(file.type + file.name) ? null : URL.createObjectURL(file);
    if (preview) set(preview);
    setPreparing((n) => n + 1);
    try {
      set(await toDataUrl(file));
      setError(null);
    } catch {
      set(null);
      setError("No se pudo abrir esa foto. Prueba con otra.");
    } finally {
      if (preview) URL.revokeObjectURL(preview);
      setPreparing((n) => n - 1);
    }
  };

  const pickObjective = async (file: File) => {
    try {
      setObjective(await toDataUrl(file));
      setPresetId(null);
      setError(null);
    } catch { setError("No se pudo abrir esa foto. Prueba con otra."); }
  };

  const upload = async (dataUrl: string | null, suffix: string, stamp: number) => {
    if (!dataUrl || !user) return null;
    try {
      const blob = await (await fetch(dataUrl)).blob();
      const path = `${user.id}/scan_${stamp}_${suffix}.jpg`;
      const { error: upErr } = await supabase.storage.from("progress-photos").upload(path, blob, { contentType: "image/jpeg" });
      return upErr ? null : path;
    } catch {
      return null;
    }
  };

  /** Una foto repetida solo se vuelve a guardar si este análisis trae el detalle que al guardado le faltaba. */
  const completes = async (next: ScanResult, scanId?: string | null) => {
    if (next.basic || (next as { estimated?: boolean }).estimated || !scanId) return false;
    const { data } = await supabase.from("scan_history").select("result").eq("id", scanId).maybeSingle();
    const old = data?.result as { basic?: boolean; estimated?: boolean } | null | undefined;
    return Boolean(old && (old.basic || old.estimated));
  };

  const analyze = async () => {
    if (!user || (!front && !back)) return;
    void hapticTap();
    setStage("analyzing");
    setError(null);
    setWarning(null);
    setNotice(null);
    try {
      const { data, error: fnErr } = await supabase.functions.invoke("analyze-physique", {
        body: {
          currentImage: front, backImage: back, objectiveImage: objective,
          height_cm: bio.height, weight_kg: bio.weight, age: bio.age, gender: bio.gender,
        },
      });
      if (fnErr) throw fnErr;
      if (data?.error) throw new Error(String(data.error));
      const r = data as ScanResult;
      void recordAcquisitionEvent("scan");
      // Igual que la app: fotos al bucket privado, resultado a scan_history y fotos a «Físico».
      setStage("saving");
      const stamp = Date.now();
      // La misma foto no entra dos veces en el historial: la que ya está guardada se reconoce por su imagen.
      const { data: savedRows } = await supabase.from("progress_photos").select("id, photo_url, scan_history_id").eq("user_id", user.id)
        .order("taken_at", { ascending: false }).order("created_at", { ascending: false }).limit(40);
      const saved = savedRows ?? [];
      const urls = saved.length ? (await signedUrlsWithExpiry("progress-photos", saved.map((p) => p.photo_url))).urls : new Map<string, string>();
      const [knownFront, knownBack] = await Promise.all([front, back].map((photo) => matchPhoto(photo, saved, (p) => urls.get(p.photo_url))));
      if ((!front || knownFront) && (!back || knownBack) && !(await completes(r, (knownFront ?? knownBack)?.scan_history_id))) {
        setNotice("Esta foto ya estaba en tus escáneres: no se ha guardado otra vez.");
        setStage("done");
        await new Promise((done) => setTimeout(done, reduceMotion ? 0 : SCAN_REVEAL_MS));
        void hapticNotify("success");
        setResult(r);
        return;
      }
      const [newFront, newBack] = await Promise.all([knownFront ? null : upload(front, "front", stamp), knownBack ? null : upload(back, "back", stamp)]);
      const frontPath = newFront ?? knownFront?.photo_url ?? null, backPath = newBack ?? knownBack?.photo_url ?? null;
      const { data: row, error: insErr } = await supabase.from("scan_history").insert({
        user_id: user.id,
        current_photo_url: frontPath,
        back_photo_url: backPath,
        result: r,
        attractiveness: r.attractiveness ?? null,
        potential: r.potential ?? null,
        physique: r.physique ?? null,
        style: r.style ?? null,
        months_with_plan: r.months_with_plan ?? null,
        emailed_to: user.email ?? null,
      }).select("id").single();
      let photosSaved = true;
      if (!insErr && row?.id) {
        // Las que ya estaban pasan a enseñar este análisis, el más completo.
        const old = [knownFront?.id, knownBack?.id].filter((id): id is string => !!id);
        if (old.length) { await supabase.from("progress_photos").update({ scan_history_id: row.id }).in("id", old); if (!newFront && !newBack) onScanned?.(); }
        const rows = [[newFront, "Scan · frente"], [newBack, "Scan · espalda"]]
          .filter((entry): entry is [string, string] => !!entry[0])
          .map(([path, note]) => ({ user_id: user.id, photo_url: path, note, taken_at: toLocalDateString(), scan_history_id: row.id }));
        if (rows.length) {
          const { error: phErr } = await supabase.from("progress_photos").insert(rows);
          if (phErr) photosSaved = false;
          else onScanned?.();
        }
      }
      const photosLost = (!!front && !frontPath) || (!!back && !backPath);
      setWarning(insErr
        ? "El análisis no se pudo guardar en tu historial."
        : (!photosSaved || photosLost) ? "Las fotos no se pudieron guardar en tu historial." : null);
      // Todos los pasos marcados: el último check se ve un instante antes del resultado.
      setStage("done");
      await new Promise((done) => setTimeout(done, reduceMotion ? 0 : SCAN_REVEAL_MS));
      // Como la app: vibración de éxito al enseñar el resultado y de error si falla.
      void hapticNotify("success");
      setResult(r);
    } catch (e) {
      void hapticNotify("error");
      setError(await scanErrorMessage(e));
    } finally {
      setStage(null);
    }
  };

  // Vuelve al formulario limpio: sin fotos ni resultado del scan anterior.
  const reset = () => {
    setResult(null);
    setError(null);
    setWarning(null);
    setNotice(null);
    setApplyState("idle");
    setApplyMessage("");
    lastApply.current = null;
    setFront(null);
    setBack(null);
  };

  const applyResultToPlan = async (retry = false) => {
    if (!user || !result || applyState === "applying") return;
    setApplyState("applying");
    const applied = await applyScanPlan(supabase, user.id, result, { retryOf: retry ? lastApply.current : null })
      .catch(() => ({ outcome: "failed" as const, priorities: [] }));
    lastApply.current = applied;
    if (applied.saved) setScanOnboarding((prev) => ({ ...prev, ...applied.saved }));
    switch (applied.outcome) {
      case "applied":
        setApplyMessage("Tu rutina y nutrición se actualizaron con el scan.");
        setApplyState("done");
        onPlanApplied?.();
        break;
      case "nutrition_only":
        setApplyMessage("Tu entrenamiento sigue igual; tus macros se ajustaron al scan.");
        setApplyState("done");
        onPlanApplied?.();
        break;
      case "unchanged":
        setApplyMessage("Tu plan ya reflejaba lo que propone el scan.");
        setApplyState("done");
        onPlanApplied?.();
        break;
      case "sent_to_coach":
        setApplyMessage("El scan quedó guardado para que tu entrenador revise el plan.");
        setApplyState("sent");
        onPlanApplied?.();
        break;
      case "custom_kept":
        setApplyMessage("Hemos conservado tu rutina personalizada. El scan queda guardado.");
        setApplyState("sent");
        break;
      case "kept":
        setApplyMessage("Tu plan gratuito mantiene su rutina. Tu plan no ha cambiado.");
        setApplyState("sent");
        break;
      case "no_changes":
        setApplyMessage("Este scan no propone cambios nuevos para tu plan.");
        setApplyState("nochanges");
        break;
      case "needs_profile":
        setApplyMessage("Completa tus datos en Ajustes antes de aplicar el scan.");
        setApplyState("error");
        break;
      case "session_expired":
        setApplyMessage("Tu sesión ha caducado. Inicia sesión de nuevo.");
        setApplyState("error");
        void supabase.auth.signOut({ scope: "local" });
        navigate(`/login?next=${encodeURIComponent("/dashboard?section=progress")}`);
        break;
      case "unknown":
        setApplyMessage("No pudimos confirmar si se aplicó. Revisa tu plan antes de reintentarlo.");
        setApplyState("error");
        break;
      default:
        setApplyMessage("No se pudo aplicar. Tu plan sigue como estaba.");
        setApplyState("error");
    }
  };

  const enter = reduceMotion ? { opacity: 0 } : { opacity: 0, y: 24 };
  const photo = front ?? back;

  return (
    <AnimatePresence mode="wait" initial={false}>
      {result ? (
        <motion.div key="result" initial={enter} animate={{ opacity: 1, y: 0 }} exit={{ opacity: 0 }}
          transition={{ duration: 0.3, ease: [0.32, 0.72, 0, 1] }} className="flex flex-col gap-[18px]">
          <ScanResultView result={result} photo={photo} objectivePhoto={objective} plan={!result.basic && (
            applyState === "idle" ? (
              <ScanApplyPlanCard
                protocol={result.protocol}
                targets={scanMacroTargets(result, scanOnboarding)}
                priorities={scanPriorities(result)}
                canApply={canApplyPlan}
                hasChanges={hasScanInferences(result, scanOnboarding ?? undefined)}
                canUpgrade={plans.plus}
                plusName={plans.plusName}
                onApply={() => void applyResultToPlan()}
                onUpgrade={() => navigate("/planes")}
                objectiveName={objective ? (presets.find((preset) => preset.id === presetId)?.name ?? "Tu objetivo") : null}
              />
            ) : (
              <section role={applyState === "error" ? "alert" : "status"} className="rounded-card bg-card p-4">
                <p className="type-headline">{applyState === "applying" ? "Aplicando el scan…" : applyState === "done" ? "Plan actualizado" : applyState === "sent" ? "Scan guardado" : applyState === "nochanges" ? "Sin cambios nuevos" : "No se pudo aplicar"}</p>
                <p className="mt-1 type-subhead text-muted-foreground">{applyState === "applying" ? "Recalculando entrenamiento y nutrición." : applyMessage}</p>
                {applyState === "error" && <Button variant="plain" size="sm" className="mt-2 px-0" onClick={() => void applyResultToPlan(true)}>Reintentar</Button>}
                {applyState === "done" && <Button variant="plain" size="sm" className="mt-2 px-0" onClick={() => navigate("/dashboard?section=training")}>Ver mi rutina</Button>}
                {applyState === "done" && <Button variant="plain" size="sm" className="ml-4 mt-2 px-0" onClick={() => navigate("/dashboard?section=nutrition")}>Ver nutrición</Button>}
              </section>
            )
          )} />
          <ScanShareButton result={result} />
          <Button variant="secondary" size="lg" className="w-full" disabled={applyState === "applying"} onClick={() => { void hapticTap(); reset(); }}>
            Hacer otro scan
          </Button>
          {notice && <p role="status" className="type-footnote text-muted-foreground">{notice}</p>}
          {/* El análisis se muestra aunque el guardado haya fallado, pero se dice. */}
          {warning && <p role="alert" className="type-footnote text-destructive">{warning}</p>}
        </motion.div>
      ) : stage ? (
        <motion.div key="analyzing" initial={{ opacity: 0 }} animate={{ opacity: 1 }} exit={{ opacity: 0 }}
          transition={{ duration: 0.2 }}>
          <ScanAnalyzing photo={photo} stage={stage} saves />
        </motion.div>
      ) : !started ? (
        <motion.div key="intro" initial={false} exit={{ opacity: 0 }} transition={{ duration: 0.2 }}
          className="mx-auto flex w-full max-w-[420px] flex-col items-center gap-4">
          <span aria-hidden="true" className="h-[132px] w-full bg-gradient-to-b from-foreground/35 to-foreground/5"
            style={{ mask: `url(${poseFront}) center / contain no-repeat`, WebkitMask: `url(${poseFront}) center / contain no-repeat` }} />
          <div className="text-center">
            <h2 className="type-title1">Escáner corporal</h2>
            <p className="mt-2 type-body text-muted-foreground">Dos fotos y menos de un minuto.</p>
          </div>
          <ul className="w-full space-y-[18px] py-1">
            {INTRO.map(([Icon, title, detail]) => (
              <li key={title} className="flex items-center gap-[18px]">
                <Icon aria-hidden="true" className="h-7 w-10 shrink-0 text-primary" strokeWidth={1.75} />
                <span>
                  <span className="block type-headline">{title}</span>
                  <span className="mt-0.5 block type-subhead text-muted-foreground">{detail}</span>
                </span>
              </li>
            ))}
          </ul>
          <Button size="lg" className="w-full" onClick={() => { void hapticTap(); setStarted(true); }}>Comenzar escáner</Button>
        </motion.div>
      ) : (
        <motion.div key="upload" initial={{ opacity: 0 }} animate={{ opacity: 1 }} exit={{ opacity: 0 }}
          transition={{ duration: 0.2 }} className="flex flex-col gap-[18px]">
          <ScanHeader
            title="Tus fotos"
            subtitle="Con una de frente basta; con las dos es más completo."
          />

          <div className="grid grid-cols-2 gap-3">
            <ScanPhotoTile title="Foto de delante" hint="Cuerpo completo" badge="Recomendada" image={front} onFile={(f) => pick(f, true)} />
            <ScanPhotoTile title="Foto de atrás" hint="Cuerpo completo" badge="Opcional" image={back} onFile={(f) => pick(f, false)} />
          </div>

          <ScanObjectivePicker
            presets={presets}
            objective={objective}
            presetId={presetId}
            onPick={(f) => void pickObjective(f)}
            onPreset={(p) => { setPresetId(p.id); setObjective(p.image_url); }}
            onClear={() => { setObjective(null); setPresetId(null); }}
          />

          <ScanTips />

          {error && <ScanErrorNotice message={error} />}
          <Button size="lg" className="h-14 w-full" disabled={(!front && !back) || preparing > 0} onClick={() => void analyze()}>
            Analizar mi físico
            <ArrowRight className="h-5 w-5" aria-hidden="true" />
          </Button>
          <ScanPrivacyNote text="Privado: solo para tu análisis · Menos de 1 minuto" />
        </motion.div>
      )}
    </AnimatePresence>
  );
}
