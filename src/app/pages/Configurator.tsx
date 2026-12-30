import { sessionFigure } from "@/app/components/session/SessionCover";
import { generatePlanGuarded } from "@/shared/lib/planShield";
import { clearConfiguratorDraft, readConfiguratorDraft, saveConfiguratorDraft } from "@/shared/lib/configuratorDraft";
import { useEffect, useRef, useState } from "react";
import { useNavigate, useSearchParams, Link } from "react-router-dom";
import { toast } from "sonner";
import { ArrowRight, CalendarDays, Camera, Check, ChevronLeft, ChevronRight, ListChecks, Dumbbell, Flame, HeartPulse, RefreshCw, Target, User, Users, type LucideIcon } from "lucide-react";
import { Button } from "@/shared/components/ui/button";
import { Input } from "@/shared/components/ui/input";
import { Checkbox } from "@/shared/components/ui/checkbox";
import { useAuth } from "@/shared/contexts/AuthContext";
import { supabase } from "@/shared/integrations/supabase/client";
import { hasCoaching } from "@/shared/lib/entitlements";
import { logConsent } from "@/shared/lib/consents";
import { track } from "@/shared/lib/analytics";
import { hapticImpact, hapticSelection, hapticTap } from "@/shared/lib/native";
import { cn } from "@/shared/lib/utils";
import { Spinner } from "@/shared/components/ui/spinner";
import PantherSays from "@/app/components/onboarding/PantherSays";
import PhotoStart from "@/app/components/onboarding/PhotoStart";
import { flushPhotoStart } from "@/shared/lib/photoStart";
import { figureImage } from "@/shared/lib/bundledFigure";
import { NAMED_STEPS, PHOTO_COPY, START_COPY, QUIZ_REPLIES, QUIZ_STEPS, daysReply, nameReply, quizProgress, withName, type QuizStepId } from "@/shared/lib/onboardingSteps";
import PageHead from "@/web/components/PageHead";
import PlanPreview from "@/app/components/PlanPreview";

const DOW = [
  { v: 1, s: "L", l: "Lunes" }, { v: 2, s: "M", l: "Martes" }, { v: 3, s: "X", l: "Miércoles" },
  { v: 4, s: "J", l: "Jueves" }, { v: 5, s: "V", l: "Viernes" }, { v: 6, s: "S", l: "Sábado" }, { v: 0, s: "D", l: "Domingo" },
];
const GOALS = [
  { v: "lose_weight", l: "Perder grasa", d: "Verte más definido", icon: Flame }, { v: "gain_muscle", l: "Ganar músculo", d: "Verte más grande y fuerte", icon: Dumbbell },
  { v: "recomp", l: "Recomposición", d: "Las dos cosas a la vez", icon: RefreshCw }, { v: "general_health", l: "Fuerza y salud", d: "Sentirte bien cada día", icon: HeartPulse },
];
const FOCUS = [
  // Foto propia por modalidad (igual que la app): gimnasio, calistenia y el collage de las dos en Mixto.
  { v: "gimnasio", l: "Pesas", figure: "Press banca" },
  { v: "calistenia", l: "Calistenia", figure: "Elevaciones de piernas" },
  { v: "mixto", l: "Híbrido", figure: "Prensa" },
];
const DURATION = [{ v: 40, l: "30–45 min" }, { v: 55, l: "45–60 min" }, { v: 75, l: "60–90 min" }];
const STRUCTURE = [
  { v: "full_body", l: "Full Body" }, { v: "torso_pierna", l: "Torso / Pierna" },
  { v: "ppl", l: "Empuje / Tirón / Pierna" }, { v: "coach", l: "No lo sé, que Autopilot elija" },
];
const MODE = [{ v: "individual", l: "Individual", icon: User }, { v: "pareja", l: "En pareja", icon: Users }];

type Cfg = {
  name: string;
  mode: string; partner_email: string; goal: string; focus: string; days: number[]; minutes: number; structure: string;
  meals: number; avoid: string; likes: string[]; dislikes: string[]; cooking: string; weight: string; checkin_dow: number; checkin_time: string; style: string;
};
const initial: Cfg = {
  name: "",
  mode: "individual", partner_email: "", goal: "", focus: "", days: [], minutes: 55, structure: "coach",
  meals: 3, avoid: "", likes: [], dislikes: [], cooking: "normal", weight: "", checkin_dow: 0, checkin_time: "19:30", style: "flexible",
};

const label = (arr: { v: string | number; l: string }[], v: string | number) => arr.find((x) => x.v === v)?.l ?? "—";

const LAST = QUIZ_STEPS.length - 1;
const stepIndex = (id: QuizStepId) => QUIZ_STEPS.findIndex((x) => x.id === id);
/** Paso al que reanudar un borrador sin saltarse datos obligatorios. */
const draftResumeStep = (cfg: Cfg): number => {
  if (!cfg.goal) return stepIndex(cfg.name ? "goal" : "name");
  if (!cfg.focus) return stepIndex("focus");
  if (cfg.mode !== "individual" && !/\S+@\S+\.\S+/.test(cfg.partner_email)) return stepIndex("mode");
  if (!Array.isArray(cfg.days) || cfg.days.length < 2) return stepIndex("days");
  return LAST;
};

type Option = { v: string | number; l: string; d?: string; icon?: LucideIcon };

/** Círculo de selección del rediseño: anillo vacío o dorado con check. */
const SelectMark = ({ on }: { on: boolean }) => (
  // Rediseño 12-2026: el check cuadrado dorado de la app (radio 7), no un círculo.
  <span aria-hidden="true" className={cn("flex h-6 w-6 shrink-0 items-center justify-center rounded-[7px] transition-colors", on ? "bg-primary text-primary-foreground" : "border-[1.5px] border-foreground/25")}>
    {on ? <Check className="h-3.5 w-3.5" strokeWidth={3} /> : null}
  </span>
);

/** Opciones con la figura de la app sobre su superficie, como las portadas de sesión. */
const FigureChoices = ({ options, value, onChange }: {
  options: { v: string; l: string; figure: string }[]; value: string; onChange: (v: string) => void;
}) => (
  <div className="grid grid-cols-3 gap-2.5">
    {options.map((o) => {
      const on = o.v === value;
      return <button key={o.v} type="button" aria-pressed={on} onClick={() => { void hapticSelection(); onChange(o.v); }}
        className={cn("relative flex aspect-[4/5] items-end overflow-hidden rounded-card tone-beige p-3 text-left transition-[transform,box-shadow] duration-200 ease-out active:scale-[0.97]", on ? "ring-[3px] ring-[hsl(var(--brand))]" : "ring-0")}>
        <img src={sessionFigure([o.figure]) ?? undefined} alt="" decoding="async" className="absolute inset-x-1 bottom-10 top-6 h-[calc(100%-4rem)] w-[calc(100%-0.5rem)] object-contain" />
        <span className="relative type-headline">{o.l}</span>
        <span className="absolute right-2 top-2"><SelectMark on={on} /></span>
      </button>;
    })}
  </div>
);

/** Cada opción en su tarjeta grande: icono, texto claro y marca; la elegida, con filo claro. */
const Choices = ({ options, isOn, onChange }: { options: Option[]; isOn: (v: string | number) => boolean; onChange: (v: string | number) => void }) => (
  <div className="space-y-2.5">
    {options.map((o) => {
      const on = isOn(o.v);
      const Icon = o.icon;
      return (
        <button key={o.v} type="button" aria-pressed={on} onClick={() => { void hapticSelection(); onChange(o.v); }}
          className={cn("flex w-full items-center gap-3.5 rounded-card bg-card px-4 py-2.5 text-left transition-[transform,box-shadow] duration-150 active:scale-[0.97]", Icon ? "min-h-[68px]" : "min-h-[54px]", on && "ring-[2.5px] ring-foreground")}>
          {Icon ? <Icon aria-hidden="true" className="mx-1 h-6 w-6 shrink-0" strokeWidth={1.6} /> : null}
          <span className="min-w-0 flex-1">
            <span className="block type-headline">{o.l}</span>
            {o.d ? <span className="block type-subhead text-muted-foreground">{o.d}</span> : null}
          </span>
          <SelectMark on={on} />
        </button>
      );
    })}
  </div>
);

const Configurator = () => {
  const { user, signOut } = useAuth();
  const navigate = useNavigate();
  const [step, setStep] = useState(0);
  const [c, setC] = useState<Cfg>(initial);
  const [accept, setAccept] = useState(false);
  const [saving, setSaving] = useState(false);
  const [showValidation, setShowValidation] = useState(false);
  const [restoredDraft, setRestoredDraft] = useState(false);
  /** La respuesta recién dada en esta pantalla: la pantera contesta a eso. */
  const [reply, setReply] = useState<string | null>(null);
  const [setDone, setSetDone] = useState(false);
  const [built, setBuilt] = useState(0);
  /** Se ha elegido empezar con una foto; `proposed`: el objetivo lo ha propuesto ese análisis. */
  const [photoStart, setPhotoStart] = useState(false);
  const [proposed, setProposed] = useState(false);
  const set = <K extends keyof Cfg>(k: K, v: Cfg[K]) => setC((p) => ({ ...p, [k]: v }));

  useEffect(() => {
    const draft = readConfiguratorDraft<Partial<Cfg>>();
    if (!draft) return;
    const merged: Cfg = { ...initial, ...draft.data };
    // Si el borrador no tiene lo imprescindible (versión antigua o incompleto),
    // no saltamos al último paso: se empieza por el primero que falte.
    setC(merged);
    setStep(draftResumeStep(merged));
    setRestoredDraft(true);
  }, []);

  // Tras verificar el correo con el cuestionario ya completo (`?guardar=1`),
  // no se reenseña el último paso: se guarda y se entra directo al plan.
  const [searchParams] = useSearchParams();
  const autoSave = searchParams.get("guardar") === "1";
  const autoSaveTried = useRef(false);
  useEffect(() => {
    if (!autoSave || autoSaveTried.current || !restoredDraft || !user) return;
    autoSaveTried.current = true;
    if (draftResumeStep(c) === LAST) void save();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [autoSave, restoredDraft, user]);

  const restart = () => {
    void hapticTap();
    clearConfiguratorDraft();
    setC(initial);
    setAccept(false);
    setShowValidation(false);
    setStep(0);
    setRestoredDraft(false);
  };

  const id = QUIZ_STEPS[step].id;
  const kilos = Number(String(c.weight).replace(",", "."));
  const first = c.name.trim().split(/\s+/)[0] ?? "";
  /** Lo que falta en esta pantalla para seguir. */
  const missing = (() => {
    switch (id) {
      case "name": return first ? null : "Dime cómo te llamas.";
      case "goal": return c.goal ? null : "Elige un objetivo";
      case "focus": return c.focus ? null : "Elige cómo te gusta entrenar";
      case "mode": return c.mode === "pareja" && !/\S+@\S+\.\S+/.test(c.partner_email) ? "Añade un email válido de tu pareja" : null;
      case "days": return c.days.length < 2 ? "Selecciona al menos 2 días para continuar." : null;
      case "try": return setDone ? null : "Marca la serie.";
      case "plan": return accept ? null : "Marca la casilla de términos y condiciones para guardar tu plan.";
      default: return null;
    }
  })();
  const go = (next: number) => { setReply(null); setShowValidation(false); setBuilt(0); setAnswered(0); setStep(next); window.scrollTo({ top: 0 }); };
  const answer = (key: string) => { setReply(QUIZ_REPLIES[key] ?? null); setShowValidation(false); setAnswered((n) => n + 1); };
  /** Una sola respuesta: con tocarla basta, la pantera contesta y sigue sola. */
  const [answered, setAnswered] = useState(0);
  const nextRef = useRef<() => void>(() => {});
  useEffect(() => {
    if (!answered || !["goal", "focus", "mode", "minutes"].includes(id) || (id === "mode" && duo)) return;
    const timer = window.setTimeout(() => nextRef.current(), 1100);
    return () => window.clearTimeout(timer);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [answered, id]);

  /**
   * El toast genérico ocultaba la causa real del fallo del upsert. Además de
   * registrarla en consola, se muestra el código y el mensaje del servidor para
   * poder diagnosticarlo sin abrir las herramientas del navegador. Si el fallo
   * es de sesión, se manda a iniciar sesión de nuevo en vez de dejar al usuario
   * en un callejón sin salida.
   */
  const reportSaveError = async (error: { message?: string; code?: string; details?: string; hint?: string }) => {
    console.error("[configurator] no se pudo guardar el onboarding", {
      code: error.code,
      message: error.message,
      details: error.details,
      hint: error.hint,
      user_id: user?.id ?? null,
    });

    // 23503 en onboarding_user_id_fkey = el JWT es válido pero la cuenta ya no
    // existe en auth.users (sesión fantasma: la cuenta se borró o se reseteó el
    // proyecto mientras esta pestaña conservaba el token). Ni reintentar ni
    // recargar lo arreglan: hay que volver a crear la cuenta.
    const ghostSession =
      error.code === "23503" && /user_id_fkey/i.test(`${error.details ?? ""} ${error.message ?? ""}`);
    if (ghostSession) {
      toast.error("Tu cuenta ya no existe en el servidor (sesión antigua). Crea la cuenta de nuevo; tus respuestas se conservan.", { duration: 12000 });
      try {
        await signOut();
      } catch {
        // Si el cierre de sesión remoto falla, la navegación al alta sigue igualmente.
      }
      // Después del signOut (que limpia borradores): conservamos las respuestas.
      saveConfiguratorDraft(c);
      navigate("/signup?from=quiz&next=/onboarding", { replace: true });
      return;
    }

    const authProblem =
      error.code === "PGRST301" ||
      /jwt|expired|not authenticated|sesión/i.test(error.message ?? "");
    if (authProblem) {
      toast.error("Tu sesión ha caducado. Vuelve a iniciar sesión y guarda el plan.", { duration: 10000 });
      navigate(`/login?next=${encodeURIComponent("/onboarding")}`);
      return;
    }
    const code = error.code ? ` (${error.code})` : "";
    toast.error(`No se pudo guardar${code}. Inténtalo de nuevo.`, {
      description: error.message,
      duration: 10000,
    });
  };

  const save = async () => {
    if (!accept) { setShowValidation(true); return; }
    if (!user) {
      saveConfiguratorDraft(c);
      track("onboarding_complete", { paid: false, anonymous: true });
      navigate("/signup?from=quiz");
      return;
    }
    // Una sesión sin correo confirmado nunca entra al panel: primero se verifica.
    if (!user.email_confirmed_at) {
      saveConfiguratorDraft(c);
      navigate("/verify-email");
      return;
    }
    setSaving(true);
    const { error } = await supabase.from("onboarding").upsert({
      user_id: user.id,
      goal: c.goal,
      primary_focus: c.focus,
      equipment_type: c.focus === "gimnasio" ? "Gimnasio" : c.focus === "calistenia" ? "Calistenia" : "Mixto",
      intensity_level: 7,
      // Las comidas son de Plus: se preguntan en Nutrición al tener Plus, no aquí.
      // Acepta «72,5» y nunca borra un peso ya guardado si el campo se deja vacío.
      ...(Number(String(c.weight).replace(",", ".")) > 30 ? { weight: Number(String(c.weight).replace(",", ".")) } : {}),
      availability: {
        days: String(c.days.length), hours: String(+(c.minutes / 60).toFixed(2)),
        training_days: c.days, session_minutes: c.minutes, structure: c.structure,
        checkin_dow: c.checkin_dow, checkin_time: c.checkin_time, coach_style: c.style,
        training_mode: c.mode, partner_email: c.mode === "pareja" ? c.partner_email : null,
      },
    }, { onConflict: "user_id" });
    if (error) { setSaving(false); void reportSaveError(error); return; }
    // El peso del cuestionario es también el primer registro de Progreso (no se vuelve a pedir).
    const kg = Number(String(c.weight).replace(",", "."));
    if (kg >= 20 && kg <= 300) {
      const today = new Date(); const pad = (n: number) => String(n).padStart(2, "0");
      await supabase.from("weight_logs").upsert(
        { user_id: user.id, weight: kg, logged_at: `${today.getFullYear()}-${pad(today.getMonth() + 1)}-${pad(today.getDate())}` },
        { onConflict: "user_id,logged_at" });
    }
    clearConfiguratorDraft();
    // La foto con la que empezó pasa a sus escáneres; si falla, la rutina no espera.
    await flushPhotoStart(user.id).catch(() => undefined);
    try {
      await Promise.all([
        logConsent("terms", true, { source: "configurator" }),
        logConsent("privacy", true, { source: "configurator" }),
        logConsent("health_data", true, { source: "configurator" }),
      ]);
    } catch { /* Best-effort browser feature; the primary flow remains available. */ }
    await supabase.from("profiles").update({ plan_status: "plan_pending" }).eq("user_id", user.id);
    const { data: profile } = await supabase.from("profiles")
      .select("payment_status, subscription_tier, subscription_status, subscription_end, stripe_payment_id")
      .eq("user_id", user.id).maybeSingle();
    if (!hasCoaching(profile)) {
      const { data: g, error: ge } = await generatePlanGuarded(supabase, { user_id: user.id }, { userId: user.id });
      if (ge || (!g?.success && !g?.protected)) toast.error("Tu configuración está guardada; la rutina se preparará en breve.");
    }
    track("onboarding_complete", { paid: hasCoaching(profile) });
    navigate("/dashboard");
  };

  const dayNames = DOW.filter((d) => c.days.includes(d.v)).map((d) => d.s).join(", ");
  const duo = c.mode === "pareja";
  const t = (solo: string, pair: string) => (duo ? pair : solo);
  const recap = [
    label(GOALS, c.goal), `${label(FOCUS, c.focus)} · ${label(MODE, c.mode)}`, `${c.days.length} días a la semana`, label(DURATION, c.minutes),
    ...(kilos > 30 ? [`${c.weight} kg`] : []),
  ];
  // Repasa las respuestas, una a una, y enseña el plan que sale de ellas.
  useEffect(() => {
    if (id !== "building") return;
    const timer = built < recap.length
      ? window.setTimeout(() => { void hapticSelection(); setBuilt((n) => n + 1); }, 380)
      : window.setTimeout(() => go(LAST), 700);
    return () => window.clearTimeout(timer);
  }, [id, built, recap.length]);

  // El plan no vuelve a «Preparando…», sino a la prueba.
  const goBack = () => { if (saving) return; if (step === 0) navigate("/"); else go(step - (id === "plan" ? 2 : 1)); };
  const next = () => {
    if (missing) { setShowValidation(true); if (id === "plan") document.getElementById("terms")?.scrollIntoView({ block: "center", behavior: "smooth" }); return; }
    if (id === "plan") { void hapticImpact(); void save(); return; }
    void hapticTap();
    saveConfiguratorDraft(c);
    // Al decir tu nombre, te saluda y sigue.
    if (id === "name") {
      if (reply) return;
      setReply(nameReply(first));
      window.setTimeout(() => go(step + 1), 1200);
      return;
    }
    go(step + 1);
  };
  nextRef.current = next;
  const action = id === "weight" && !(kilos > 30) ? "Ahora no" : id === "plan" ? (user ? "Guardar mi plan" : "Guardar mi plan gratis") : "Continuar";
  const { title: plain, detail: hint, panther } = QUIZ_STEPS[step];
  const title = NAMED_STEPS.includes(id) ? withName(first, plain) : plain;
  const detail = id === "plan" && user ? "Confirma y lo guardo." : id === "goal" && proposed ? PHOTO_COPY.proposal : hint;
  const calisthenics = c.focus === "calistenia";
  const exercise = calisthenics ? "Elevaciones de piernas" : "Press banca";
  const figure = figureImage(exercise, false, true);

  if (photoStart) return (
    <PhotoStart onBack={() => setPhotoStart(false)} onDone={(goal) => {
      const known = GOALS.some((item) => item.v === goal);
      if (known) set("goal", goal as string);
      setProposed(known);
      setPhotoStart(false);
      go(stepIndex("name"));
    }} />
  );

  return (
    <div className="flex min-h-[100dvh] flex-col bg-background text-foreground" style={{ paddingTop: "var(--safe-top, 0px)" }}>
      <PageHead title="Diseña tu plan · Autopilot" description="Configura tu plan de entrenamiento y nutrición en un minuto." path="/onboarding" />
      <header className="sticky top-0 z-10 bg-background">
        <div className="mx-auto flex h-14 w-full max-w-xl items-center gap-1 pl-2 pr-4">
          <button type="button" aria-label="Atrás" onClick={() => { void hapticTap(); goBack(); }} className="flex h-11 w-11 shrink-0 items-center justify-center rounded-full active:opacity-60"><ChevronLeft className="h-6 w-6" strokeWidth={2.5} /></button>
          {/* El avance ya empieza empezado: saludar también cuenta. */}
          <div className="h-1.5 flex-1 overflow-hidden rounded-full bg-secondary" role="progressbar" aria-label={`Paso ${step + 1} de ${QUIZ_STEPS.length}`} aria-valuemin={1} aria-valuemax={QUIZ_STEPS.length} aria-valuenow={step + 1}>
            <div className="relative h-full rounded-full bg-primary transition-[width] duration-500 ease-out" style={{ width: `${quizProgress(step) * 100}%` }}></div>
          </div>
        </div>
      </header>

      <main key={step} className={cn("mx-auto flex w-full max-w-xl flex-1 flex-col gap-6 px-4 pb-6 pt-3 animate-in fade-in slide-in-from-right-8 duration-300 motion-reduce:animate-none", id === "hello" && "justify-center")}>
        <PantherSays panther={panther} title={title} detail={detail} reply={reply} big={id === "hello"} />

        {/* Tú eliges cómo empezar; los dos caminos acaban en tu rutina. */}
        {id === "hello" && (
          <div className="space-y-2.5">
            {([[START_COPY.questions, START_COPY.questionsDetail, ListChecks, next], [START_COPY.photo, START_COPY.photoDetail, Camera, () => { void hapticTap(); setPhotoStart(true); }]] as const).map(([title, line, Icon, run], i) => (
              <button key={title} type="button" onClick={run} className={cn("flex min-h-[72px] w-full items-center gap-4 rounded-card px-5 py-3 text-left transition-transform duration-150 active:scale-[0.98]", i === 0 ? "bg-foreground text-background" : "bg-card")}>
                <Icon aria-hidden="true" className="h-6 w-6 shrink-0" strokeWidth={1.75} />
                <span className="min-w-0 flex-1"><span className="block type-headline">{title}</span><span className="block type-subhead opacity-70">{line}</span></span>
                <ChevronRight aria-hidden="true" className="h-4 w-4 shrink-0 opacity-50" strokeWidth={2.5} />
              </button>
            ))}
          </div>
        )}

        {restoredDraft && id === "plan" ? (
          <div className="flex items-center justify-between gap-3 rounded-card bg-card px-4 py-2">
            <p className="type-footnote text-muted-foreground">Hemos recuperado tus respuestas anteriores.</p>
            <Button type="button" variant="plain" size="sm" className="h-11 shrink-0 px-3" onClick={restart}>Empezar de nuevo</Button>
          </div>
        ) : null}

        {id === "name" && (
          <Input type="text" autoFocus autoCapitalize="words" autoComplete="given-name" enterKeyHint="next" maxLength={40} aria-label="Tu nombre" placeholder="Tu nombre" value={c.name}
            className="h-16 rounded-card text-center text-[24px] font-bold" onKeyDown={(e) => { if (e.key === "Enter") next(); }} onChange={(e) => { set("name", e.target.value); setShowValidation(false); }} />
        )}
        {id === "goal" && <Choices options={GOALS} isOn={(v) => v === c.goal} onChange={(v) => { set("goal", String(v)); answer(String(v)); }} />}
        {id === "focus" && <FigureChoices options={FOCUS} value={c.focus} onChange={(v) => { set("focus", v); answer(v); }} />}
        {id === "mode" && (
          <div className="space-y-2.5">
            <Choices options={MODE} isOn={(v) => v === c.mode} onChange={(v) => { set("mode", String(v)); answer(String(v)); }} />
            {duo && <Input type="email" inputMode="email" autoComplete="off" autoCapitalize="none" autoCorrect="off" spellCheck={false} enterKeyHint="done" aria-label="Email de tu pareja de entreno" placeholder="Email de tu pareja de entreno" value={c.partner_email} onChange={(e) => set("partner_email", e.target.value)} />}
          </div>
        )}
        {id === "days" && <Choices options={DOW} isOn={(v) => c.days.includes(Number(v))} onChange={(v) => {
          const days = c.days.includes(Number(v)) ? c.days.filter((x) => x !== v) : [...c.days, Number(v)];
          set("days", days); setReply(daysReply(days.length)); setShowValidation(false);
        }} />}
        {id === "minutes" && <Choices options={DURATION} isOn={(v) => v === c.minutes} onChange={(v) => { set("minutes", Number(v)); answer(String(v)); }} />}
        {id === "weight" && (
          <label className="flex items-baseline justify-center gap-2 rounded-card bg-card py-8">
            <input type="text" inputMode="decimal" enterKeyHint="done" autoComplete="off" autoFocus aria-label="Tu peso en kg" placeholder="72" value={c.weight}
              onChange={(e) => {
                const clean = e.target.value.replace(/[^\d.,]/g, "").slice(0, 5);
                set("weight", clean); setReply(Number(clean.replace(",", ".")) > 30 ? QUIZ_REPLIES.weight : null);
              }}
              style={{ width: `${Math.max(String(c.weight).length, 2) + 0.4}ch` }} className="type-figure bg-transparent text-right text-[64px] leading-none outline-none placeholder:text-muted-foreground/40" />
            <span className="type-title1 text-muted-foreground">kg</span>
          </label>
        )}
        {/* Una serie de verdad, con su animación: se entiende la app antes de pedir nada. No se guarda. */}
        {id === "try" && (
          <div className="space-y-4">
            {figure ? <div className="tone-beige cover-light overflow-hidden rounded-card py-4"><img src={figure} alt="" className="cover-figure mx-auto h-[210px] object-contain" /></div> : null}
            <section className="space-y-3 rounded-card bg-card p-4">
              <h2 className="type-title2">{exercise}</h2>
              <div className="flex items-center text-center">
                {[["Serie", "1"], ["kg", calisthenics ? "—" : "40"], ["Reps", "10"]].map(([k, v]) => (
                  <div key={k} className="flex-1"><p className="type-footnote text-muted-foreground">{k}</p><p className="type-figure text-[26px]">{v}</p></div>
                ))}
                <button type="button" aria-label="Marcar la serie como hecha" aria-pressed={setDone} onClick={() => { if (setDone) return; void hapticImpact(); setSetDone(true); answer("try"); }}
                  className={cn("flex h-14 w-14 shrink-0 items-center justify-center rounded-[14px] transition-[transform,background-color] duration-300 active:scale-90", setDone ? "bg-primary text-primary-foreground" : "bg-secondary text-muted-foreground")}><Check className="h-6 w-6" strokeWidth={3} /></button>
              </div>
              <p className="type-footnote text-muted-foreground">Es solo una prueba: no se guarda.</p>
            </section>
          </div>
        )}
        {id === "building" && (
          <ul className="rounded-card bg-card">
            {recap.map((row, i) => (
              <li key={row} className={cn("flex min-h-[60px] items-center gap-3 px-4 type-headline transition-colors", i < built ? "" : "text-muted-foreground")}><SelectMark on={i < built} />{row}</li>
            ))}
          </ul>
        )}
        {id === "plan" && (
          <>
            {/* Resumen en filas con icono y lo que incluye el plan (diseño ChatGPT). */}
            <section className="overflow-hidden rounded-card bg-card animate-fade-in" aria-label={`Días de entreno: ${dayNames}`}>
              {[
                { icon: Target, k: "Objetivo", v: label(GOALS, c.goal) },
                { icon: Dumbbell, k: "Tipo de entrenamiento", v: label(FOCUS, c.focus) },
                { icon: duo ? Users : User, k: "Modalidad", v: label(MODE, c.mode) },
                { icon: CalendarDays, k: t("Tu semana", "Vuestra semana"), v: `${c.days.length} días (${dayNames}) · ${label(DURATION, c.minutes)}` },
              ].map((row, i) => (
                <div key={row.k} className={cn("flex items-center gap-4 px-5 py-3.5", i > 0 && "border-t border-border")}>
                  <row.icon className="h-6 w-6 shrink-0 text-primary" strokeWidth={1.5} aria-hidden="true" />
                  <div className="min-w-0">
                    <p className="type-footnote text-muted-foreground">{row.k}</p>
                    <p className="type-headline">{row.v}</p>
                  </div>
                </div>
              ))}
            </section>
            {duo && <p className="-mt-2 px-1 type-footnote text-muted-foreground">Mismo calendario, cargas adaptadas a cada uno.</p>}
            <PlanPreview focus={c.focus} goal={c.goal} weight={kilos > 30 ? kilos : undefined} days={c.days.length} registered={Boolean(user)} hideHeader />
            <label id="terms" className="flex min-h-[44px] items-start gap-3 px-4 type-footnote text-muted-foreground">
              <Checkbox checked={accept} onCheckedChange={(v) => { void hapticSelection(); setAccept(!!v); }} className="mt-0.5" />
              <span>Acepto los <Link to="/legal/terminos" className="text-primary">términos</Link>, la <Link to="/legal/privacidad" className="text-primary">privacidad</Link> y el tratamiento de mis datos de salud para preparar mi plan.</span>
            </label>
          </>
        )}
      </main>

      {id === "building" || id === "hello" ? null : (
        <footer className="sticky bottom-0 bg-background" style={{ paddingBottom: "var(--safe-bottom, 0px)" }}>
          <div className="mx-auto w-full max-w-xl px-4 py-3">
            {showValidation && missing ? <p role="alert" className="mb-2 text-center type-footnote text-destructive">{missing}</p> : null}
            <Button variant="hero" size="lg" className="w-full" onClick={next} disabled={saving}>
              {saving && <Spinner size="sm" className="mr-2 text-primary-foreground" label="Guardando" />}
              {action}
              {id === "plan" && !saving && <ArrowRight className="ml-1 h-5 w-5" aria-hidden="true" />}
            </Button>
          </div>
        </footer>
      )}
    </div>
  );
};

export default Configurator;
