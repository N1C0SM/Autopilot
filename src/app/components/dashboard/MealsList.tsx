import { dayKcal } from "@/shared/lib/dayKcal";
import { claimMealsAutoGenerate, mealsDoneKey, readMealsDone } from "@/shared/lib/mealsDone";
import { useEffect, useRef, useState, type ReactNode } from "react";
import { supabase } from "@/shared/integrations/supabase/client";
import { Carrot, Check, Clock, Coffee, CookingPot, MoreHorizontal, RefreshCw, SlidersHorizontal, UserRound, Utensils } from "lucide-react";
import { hapticNotify, hapticTap } from "@/shared/lib/native";
import { toast } from "sonner";
import { cn } from "@/shared/lib/utils";
import { Button } from "@/shared/components/ui/button";
import {
  AlertDialog,
  AlertDialogAction,
  AlertDialogCancel,
  AlertDialogContent,
  AlertDialogDescription,
  AlertDialogFooter,
  AlertDialogHeader,
  AlertDialogTitle,
} from "@/shared/components/ui/alert-dialog";
import {
  DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuTrigger,
} from "@/shared/components/ui/dropdown-menu";
import { EmptyState } from "@/shared/components/ui/empty-state";
import { Spinner } from "@/shared/components/ui/spinner";
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from "@/shared/components/ui/dialog";
import type { MacroTargets } from "@/shared/lib/nutrition";
import { nutritionMacroError } from "@/shared/lib/nutritionValidation";
import { useMealPhoto } from "@/shared/hooks/useSessionCover";
import { MEAL_COUNTS, readCount, readLikes, writeCount } from "@/shared/lib/foodPrefs";
import { fastImage } from "@/shared/lib/fastImage";
import { BRAND_PHOTOS } from "@/shared/lib/brandPhotos";
import { groupedInt } from "@/shared/lib/workoutSummaryFormat";
import { mealIngredients, mealMacroDetail, mealMacroLabel, mealMacros, sumMacros, type PlanMeal } from "@/shared/lib/mealMacros";
import MealCover from "@/app/components/dashboard/MealCover";
import NutritionHero, { NutritionEstimateNote } from "@/app/components/dashboard/NutritionHero";
import NutritionPlusSection from "@/app/components/dashboard/NutritionPlusSection";
import NutritionSetup, { NUTRITION_SETUP_COPY } from "@/app/components/dashboard/NutritionSetup";
import { MacrosWeightCard } from "@/app/components/dashboard/BasicNutrition";

/** Textos de Nutrición con Plus que la app repite tal cual (NutritionView). */
export const MEALS_COPY = {
  preparingTitle: "Preparando tus comidas…",
  preparingDetail: "Con tus macros y lo que te gusta.",
  readyTitle: "Tus comidas de hoy",
  readyDetail: "Te las preparamos con tus macros y lo que te gusta.",
  readyAction: "Preparar mis comidas",
  changeMeals: "Cambiar mis comidas",
  countTitle: "¿Cuántas comidas quieres al día?",
  regenerateFailed: "Tus comidas siguen aquí. Prueba a regenerarlas en unos minutos.",
  weightTitle: "Añade tu peso",
  weightDetail: "Con tu peso calculamos tus macros. Hasta entonces, las comidas son orientativas.",
} as const;

/** Icono de cada momento del día (`symbol(_:)` en la app). */
const mealIcon = (name: string) => {
  const n = name.toLowerCase();
  if (n.includes("desayuno")) return Coffee;
  if (n.includes("cena")) return CookingPot;
  if (/merienda|snack|media/.test(n)) return Carrot;
  return Utensils;
};

/** El icono de su momento, el mismo estilo en todas; la foto del plato, en su detalle. */
const MealIcon = ({ name, dim }: { name: string; dim: boolean }) => {
  const Icon = mealIcon(name);
  return <span aria-hidden="true" className={cn("grid h-[54px] w-[54px] shrink-0 place-items-center transition-opacity", dim && "opacity-50")}><Icon className="h-6 w-6" strokeWidth={1.6} /></span>;
};

interface Props {
  meals: PlanMeal[];
  macros?: MacroTargets | null;
  onOpenProfile?: () => void;
  userId?: string;
  /** Con Plus y sin comidas, se generan solas con el onboarding y se avisa al padre. */
  onMealsGenerated?: () => void;
}

const todayKey = (userId?: string) => mealsDoneKey(userId);

/** Enteros con punto de miles siempre («1.234 kcal»), como `NumberText.grouped` en la app. */
const fmt = groupedInt;

/** Aviso tranquilo en una tarjeta: título, una línea y la acción si la hay. */
const QuietNotice = ({ title, role, action, children }: {
  title: string;
  role?: string;
  action?: ReactNode;
  children: ReactNode;
}) => (
  <div role={role} className="surface-card p-4">
    <p className="type-headline">{title}</p>
    <p className="mt-0.5 type-subhead text-muted-foreground">{children}</p>
    {action}
  </div>
);

// Plato de referencia para las tarjetas sin comidas: una sola foto compartida por todos.
const DEFAULT_DISH = "Pollo a la plancha con arroz integral y verduras asadas";

/**
 * Nutrición con Plus, minimalista: la tarjeta del día (calorías y macros) arriba y «Comidas de hoy» como una lista limpia (foto, nombre, plato y kcal con macros en
 * una línea tranquila, y el check). «Regenerar comidas» y «Actualizar mis datos» van en «···».
 * Igual que `NutritionView` en la app nativa.
 */
const MealsList = ({ meals, macros, onOpenProfile, userId, onMealsGenerated }: Props) => {
  const emptyMealPhoto = useMealPhoto(DEFAULT_DISH) || BRAND_PHOTOS.meal;
  const [done, setDone] = useState<Set<string>>(new Set());
  const [selectedMealName, setSelectedMealName] = useState<string | null>(null);
  const selectedMeal = meals.find((meal) => meal.name === selectedMealName) ?? null;
  const selectedMealPhoto = useMealPhoto(selectedMeal?.description || selectedMeal?.name || DEFAULT_DISH);

  useEffect(() => {
    setDone(new Set(readMealsDone(userId)));
  }, [userId]);

  const setMealDone = (name: string, on: boolean) => {
    setDone((prev) => {
      const next = new Set(prev);
      if (on) next.add(name); else next.delete(name);
      try { localStorage.setItem(todayKey(userId), JSON.stringify(Array.from(next))); } catch { /* ignore */ }
      return next;
    });
    // Hoy escucha este evento para refrescar su anillo de comidas sin remount.
    queueMicrotask(() => window.dispatchEvent(new Event("autopilot:meals-updated")));
  };
  const toggle = (name: string) => {
    const on = !done.has(name);
    void hapticTap();
    setMealDone(name, on);
    // Marcar es al momento, con «Deshacer» unos segundos (como en el iPhone).
    if (on) toast(`${name} hecha`, { duration: 5000, action: { label: "Deshacer", onClick: () => setMealDone(name, false) } });
  };

  // Plus sin comidas: se preparan una vez, en el servidor, con las preferencias del onboarding
  // (sync-nutrition-macros comprueba el acceso a nutrición antes de generar nada).
  const [generating, setGenerating] = useState(false);
  /** Recién hechas: entran una detrás de otra, no de golpe. */
  const [fresh, setFresh] = useState(false);
  const [generateFailed, setGenerateFailed] = useState(false);
  const [noAccess, setNoAccess] = useState(false);
  const [confirmingNew, setConfirmingNew] = useState(false);
  const asked = useRef(false);
  /** Una sola petición a la vez (la automática y el botón no se pisan). */
  const inflight = useRef(false);
  const generate = async () => {
    if (inflight.current) return;
    inflight.current = true;
    asked.current = true;
    setGenerating(true);
    setGenerateFailed(false);
    const { data, error } = await supabase.functions.invoke("sync-nutrition-macros", { body: { regenerate_meals: true } });
    inflight.current = false;
    setGenerating(false);
    if (data?.reason === "no_access") { setNoAccess(true); return; }
    if (error || !data?.meals_updated) { setGenerateFailed(true); return; }
    void hapticNotify("success");
    setFresh(true);
    window.dispatchEvent(new Event("autopilot:nutrition-plan-updated"));
    onMealsGenerated?.();
  };
  // Las comidas son de Plus: si nunca dijo qué le gusta comer, se le pregunta antes de prepararlas.
  const [setupOpen, setSetupOpen] = useState(false);
  const [needsSetup, setNeedsSetup] = useState<boolean | null>(null);
  useEffect(() => {
    if (meals.length || !onMealsGenerated || asked.current) return;
    // Una vez al día como mucho: si ya se intentó hoy, queda «Preparar mis comidas».
    const auto = () => {
      if (claimMealsAutoGenerate(userId)) void generate();
      else { asked.current = true; setGenerateFailed(true); }
    };
    if (!userId) { auto(); return; }
    let alive = true;
    void supabase.from("onboarding").select("nutrition_preferences").eq("user_id", userId).maybeSingle().then(({ data }) => {
      if (!alive) return;
      // Sin saber cuántas comidas quiere (o qué le gusta), primero se le pregunta.
      const prefs = data?.nutrition_preferences ?? "";
      const missing = !readCount(prefs) || !readLikes(prefs).length;
      setNeedsSetup(missing);
      if (!missing) auto();
    });
    return () => { alive = false; };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [meals.length]);

  // Con comidas ya hechas: si nunca dijo cuántas quiere, se pregunta encima, a un toque.
  const [asksCount, setAsksCount] = useState(false);
  useEffect(() => {
    if (!meals.length || !userId || !onMealsGenerated) return;
    let alive = true;
    void supabase.from("onboarding").select("nutrition_preferences").eq("user_id", userId).maybeSingle().then(({ data }) => {
      if (alive && data) setAsksCount(!readCount(data.nutrition_preferences ?? ""));
    });
    return () => { alive = false; };
  }, [meals.length, userId, onMealsGenerated]);
  const chooseCount = async (n: number) => {
    void hapticTap();
    setAsksCount(false); setGenerating(true);
    const { data } = await supabase.from("onboarding").select("nutrition_preferences, availability").eq("user_id", userId!).maybeSingle();
    const { error } = data ? await supabase.from("onboarding").update({
      nutrition_preferences: writeCount(data.nutrition_preferences ?? "", n),
      availability: { ...((data.availability as Record<string, unknown> | null) ?? {}), meals_per_day: n },
    } as never).eq("user_id", userId!) : { error: true };
    if (error) { setAsksCount(true); setGenerating(false); toast.error("No se pudo guardar. Inténtalo de nuevo."); return; }
    void generate();
  };
  // Lo que hace el recorrido, sin guardar nada: la primera comida abierta o marcada un momento.
  const [tour, setTour] = useState<string | null>(null);
  useEffect(() => {
    let timer = 0;
    const tap = (e: Event) => {
      const id = (e as CustomEvent<string>).detail;
      if (id !== "meal" && id !== "mealCheck") return;
      setTour(id); window.clearTimeout(timer); timer = window.setTimeout(() => setTour(null), 2400);
    };
    window.addEventListener("autopilot:tour-tap", tap);
    return () => { window.clearTimeout(timer); window.removeEventListener("autopilot:tour-tap", tap); };
  }, []);

  const ratio = meals.length ? meals.filter((m) => done.has(m.name)).length / meals.length : 0;
  const p = Number(macros?.protein) || 0;
  const c = Number(macros?.carbs) || 0;
  const f = Number(macros?.fats) || 0;
  const kcal = dayKcal(macros?.calories, p, c, f);
  const targetError = macros ? nutritionMacroError(macros) : null;

  const hasMeals = meals.length > 0;
  const tourRecipe = hasMeals ? mealIngredients(meals[0]).map((x) => `${x.food} ${x.amount}`).join(" · ") || meals[0].description : null;
  // Sin comidas ni objetivos: sin peso no hay macros, así que se piden aquí mismo (como la app).
  if (!hasMeals && kcal <= 0) {
    return (
      <div className="mx-auto w-full max-w-[680px] lg:max-w-none space-y-3.5">
        {userId ? (
          // Al guardar el peso, Nutrición vuelve a leer el plan con sus macros nuevos (Dashboard).
          <MacrosWeightCard userId={userId} onSaved={() => window.dispatchEvent(new Event("autopilot:nutrition-plan-updated"))} />
        ) : (
          <EmptyState
            photo={emptyMealPhoto ?? undefined}
            card
            className="rounded-card border-0"
            icon={Clock}
            title="Tu plan de comidas, en camino"
            description="En cuanto tengamos tus macros, verás aquí tus calorías y tus comidas del día."
          />
        )}
      </div>
    );
  }

  const showTargets = Boolean(macros) && kcal > 0 && !targetError;
  const doneCount = meals.filter((meal) => done.has(meal.name)).length;
  const remaining = meals.length - doneCount;
  // Con comidas, cada una lleva sus macros y todas suman el objetivo exacto: al marcarlas
  // se suman al resumen (estimado según el plan; no se pesa lo que se come).
  const tracking = hasMeals && showTargets;
  const perMeal = tracking ? mealMacros(meals, { kcal, protein: p, carbs: c, fats: f }) : [];
  const eaten = sumMacros(perMeal.filter((_, i) => done.has(meals[i].name) || (tour === "mealCheck" && i === 0)));
  const selectedMealIndex = selectedMeal ? meals.indexOf(selectedMeal) : -1;
  const selectedMealMacros = perMeal[selectedMealIndex];

  // Sin comidas: la invitación a prepararlas, siempre debajo del anillo.
  const invite = needsSetup && userId && !generating ? (
    // Primera vez con Plus: una invitación; las preguntas van en su hoja, no en medio de la pantalla.
    <MealCover title={NUTRITION_SETUP_COPY.title} lines={[NUTRITION_SETUP_COPY.detail]} photo={emptyMealPhoto}
      action={{ label: "Empezar", run: () => { void hapticTap(); setSetupOpen(true); } }} />
  ) : generating || (onMealsGenerated && !generateFailed) ? (
    <MealCover title={MEALS_COPY.preparingTitle} lines={[MEALS_COPY.preparingDetail]} photo={emptyMealPhoto} loading />
  ) : (
    <MealCover title={MEALS_COPY.readyTitle} lines={[MEALS_COPY.readyDetail]} photo={emptyMealPhoto}
      action={{ label: MEALS_COPY.readyAction, run: () => { void hapticTap(); void generate(); } }} />
  );

  return (
    <div className="mx-auto w-full max-w-[680px] flex flex-col gap-3.5 lg:grid lg:grid-cols-[minmax(0,1fr)_minmax(0,1.4fr)] lg:items-start lg:gap-5 lg:max-w-none">
      {/* En PC, el día a la izquierda y las comidas a su lado. */}
      <div className="contents lg:flex lg:flex-col lg:gap-3.5">
      {/* Primero el día en un anillo; debajo, tus comidas. Sin comidas, la invitación a prepararlas. */}
      {showTargets ? (
        // La tarjeta del día: con comidas suma lo marcado.
        <NutritionHero target={{ kcal, protein: p, carbs: c, fats: f }} eaten={tracking ? eaten : null} onEdit={onOpenProfile} />
      ) : hasMeals && (
        <section aria-label="Resumen de hoy" className="surface-card p-4">
          <div className="flex items-center gap-2">
            <h2 className="flex-1 type-headline">Hoy</h2>
            <span className="type-subhead text-muted-foreground">
              {remaining === 0
                ? "Día completo"
                : `Te ${remaining === 1 ? "queda" : "quedan"} ${remaining} ${remaining === 1 ? "comida" : "comidas"}`}
            </span>
          </div>
          <p className="mt-4 flex items-baseline gap-1.5">
            <span className="type-figure text-[34px] leading-none tabular-nums">{doneCount}</span>
            <span className="type-title3 text-muted-foreground">de {meals.length} {meals.length === 1 ? "comida" : "comidas"}</span>
          </p>
          <div role="progressbar" aria-label={`${doneCount} de ${meals.length} comidas hechas hoy`} aria-valuemin={0} aria-valuemax={100} aria-valuenow={Math.round(ratio * 100)}
            className="mt-3.5 h-2 overflow-hidden rounded-full bg-secondary">
            <span className="block h-full rounded-full bg-primary transition-[width] duration-500 ease-out motion-reduce:transition-none" style={{ width: `${ratio * 100}%` }} />
          </div>
        </section>
      )}

      {targetError && (
        <QuietNotice role="alert" title="Objetivos pendientes de revisión">
          {targetError} Las comidas guardadas siguen disponibles.
        </QuietNotice>
      )}

      {hasMeals && !macros && (
        <QuietNotice
          title={MEALS_COPY.weightTitle}
          action={onOpenProfile ? (
            <Button variant="secondary" className="mt-3 w-full" onClick={() => { void hapticTap(); onOpenProfile(); }}>
              Añadir peso
            </Button>
          ) : undefined}
        >
          {MEALS_COPY.weightDetail}
        </QuietNotice>
      )}

      </div>
      <div className="contents lg:flex lg:flex-col lg:gap-3.5">
      {!hasMeals ? (noAccess ? <NutritionPlusSection /> : invite) : (
        // «Comidas de hoy», en una sola tarjeta como «Tu semana»: título, lo hecho, «···» y una fila por comida.
        <>
        {asksCount && !generating && (
          <section aria-labelledby="meal-count-title" className="surface-card p-4">
            <h2 id="meal-count-title" className="type-headline">{MEALS_COPY.countTitle}</h2>
            <div className="mt-3 grid grid-cols-4 gap-2">
              {MEAL_COUNTS.map((n) => (
                <button key={n} type="button" aria-label={`${n} comidas al día`} onClick={() => void chooseCount(n)}
                  className="h-[46px] rounded-[14px] bg-secondary type-headline tabular-nums transition-transform active:scale-[0.97] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">{n}</button>
              ))}
            </div>
          </section>
        )}
        <section aria-labelledby="meals-today-title" className="surface-card px-4">
          <div className="flex min-h-11 items-center gap-1 pt-1">
            <h2 id="meals-today-title" className="flex-1 type-headline">Comidas de hoy</h2>
            {!generating && <span className="type-subhead tabular-nums text-muted-foreground">{doneCount} de {meals.length}</span>}
            {generating ? (
              <span role="status" className="flex items-center gap-2 type-footnote text-muted-foreground">
                <Spinner size="sm" label="Regenerando…" />
                Regenerando…
              </span>
            ) : (
              <DropdownMenu modal={false}>
                <DropdownMenuTrigger asChild>
                  <button
                    type="button"
                    data-tour="mealMenu"
                    aria-label="Más opciones de las comidas"
                    onClick={() => void hapticTap()}
                    className="-mr-3 grid h-11 w-11 shrink-0 place-items-center rounded-full text-muted-foreground transition-colors active:bg-secondary focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
                  >
                    <MoreHorizontal className="h-5 w-5" aria-hidden="true" />
                  </button>
                </DropdownMenuTrigger>
                <DropdownMenuContent align="end">
                  {userId && (
                    <DropdownMenuItem onSelect={() => setSetupOpen(true)}>
                      <SlidersHorizontal className="h-4 w-4" aria-hidden="true" /> {MEALS_COPY.changeMeals}
                    </DropdownMenuItem>
                  )}
                  <DropdownMenuItem onSelect={() => setConfirmingNew(true)}>
                    <RefreshCw className="h-4 w-4" aria-hidden="true" /> Regenerar comidas
                  </DropdownMenuItem>
                  {onOpenProfile && (
                    <DropdownMenuItem onSelect={() => onOpenProfile()}>
                      <UserRound className="h-4 w-4" aria-hidden="true" /> Actualizar mis datos
                    </DropdownMenuItem>
                  )}
                </DropdownMenuContent>
              </DropdownMenu>
            )}
          </div>
          {/* Mientras se rehacen, las de antes respiran apagadas. */}
          <ul className={cn("transition-opacity duration-500", generating && "pointer-events-none opacity-40 motion-safe:animate-pulse")}>
            {meals.map((meal, i) => {
              const isDone = done.has(meal.name) || (tour === "mealCheck" && i === 0);
              const own = perMeal[i];
              return (
                // Key por comida, no por índice: al regenerar el plan la fila se remonta
                // y su foto no hereda la del plato anterior.
                <li key={`${meal.name}·${meal.description}`} className={cn("group/row", fresh && "motion-safe:animate-in motion-safe:fade-in motion-safe:slide-in-from-bottom-3 fill-mode-both duration-500")} style={fresh ? { animationDelay: `${i * 90}ms` } : undefined}>
                  <div className={cn("flex min-h-[72px] items-center gap-2", i < meals.length - 1 && "sep-b")}>
                    <button
                      type="button"
                      data-tour={i === 0 ? "meal" : undefined}
                      onClick={() => { void hapticTap(); setSelectedMealName(meal.name); }}
                      aria-label={`Ver detalle de ${meal.name}`}
                      className="flex min-w-0 flex-1 items-center gap-3 py-2 text-left transition-opacity duration-150 active:opacity-70 focus-visible:bg-accent focus-visible:outline-none"
                    >
                      <MealIcon name={meal.name} dim={isDone} />
                      <span className="min-w-0 flex-1">
                        <span className={cn("flex items-baseline gap-2 transition-colors duration-150", isDone && "text-muted-foreground")}>
                          <span className="min-w-0 flex-1 break-words type-headline">{meal.name}</span>
                          {own && <span aria-hidden="true" className="shrink-0 type-subhead tabular-nums">{fmt(own.kcal)} kcal</span>}
                        </span>
                        {meal.description && <span className="mt-0.5 line-clamp-1 type-subhead text-muted-foreground">{meal.description}</span>}
                        {own && (
                          <span className="mt-0.5 block type-footnote tabular-nums text-muted-foreground">
                            <span aria-hidden="true">{mealMacroDetail(own)}</span>
                            <span className="sr-only">{mealMacroLabel(own)}</span>
                          </span>
                        )}
                      </span>
                    </button>
                    <button
                      type="button"
                      data-tour={i === 0 ? "mealCheck" : undefined}
                      onClick={() => toggle(meal.name)}
                      aria-label={`${isDone ? "Desmarcar" : "Marcar"} ${meal.name} como hecha`}
                      aria-pressed={isDone}
                      className="grid h-11 w-11 shrink-0 place-items-center rounded-full transition-colors active:bg-secondary focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
                    >
                      <span aria-hidden="true" className={cn("flex h-[30px] w-[30px] items-center justify-center rounded-[10px] transition-[background-color,transform] duration-150 ease-out group-active/row:scale-90", isDone ? "bg-[hsl(var(--brand))]" : "bg-foreground/10")}>
                        <Check className={cn("h-4 w-4", isDone ? "text-black" : "text-muted-foreground/60")} strokeWidth={3} />
                      </span>
                    </button>
                  </div>
                  {tour === "meal" && i === 0 && (
                    <p className="pb-3 pl-[66px] type-subhead text-muted-foreground animate-in fade-in duration-300">
                      {tourRecipe}
                    </p>
                  )}
                </li>
              );
            })}
          </ul>
          {generateFailed && !generating && (
            <p role="status" className="pb-4 type-footnote text-muted-foreground">{MEALS_COPY.regenerateFailed}</p>
          )}
        </section>
        </>
      )}
      {showTargets && <NutritionEstimateNote />}
      </div>
      <Dialog open={setupOpen} onOpenChange={setSetupOpen}>
        <DialogContent className="max-h-[92dvh] pb-0 sm:max-w-md">
          {userId && <NutritionSetup userId={userId} onDone={() => { setSetupOpen(false); setNeedsSetup(false); setAsksCount(false); void generate(); }} />}
        </DialogContent>
      </Dialog>
      <AlertDialog open={confirmingNew} onOpenChange={setConfirmingNew}>
        <AlertDialogContent>
          <AlertDialogHeader>
            <AlertDialogTitle>¿Regenerar tus comidas?</AlertDialogTitle>
            <AlertDialogDescription>
              Recalcularemos el plan de comidas con tus datos actuales y sustituirá a las comidas guardadas cuando termine. El plan de entrenamiento no cambia.
            </AlertDialogDescription>
          </AlertDialogHeader>
          <AlertDialogFooter stacked>
            <AlertDialogCancel>Ahora no</AlertDialogCancel>
            <AlertDialogAction onClick={() => void generate()}>Regenerar comidas</AlertDialogAction>
          </AlertDialogFooter>
        </AlertDialogContent>
      </AlertDialog>
      <Dialog open={selectedMeal !== null} onOpenChange={(open) => { if (!open) setSelectedMealName(null); }}>
        {selectedMeal && (
          <DialogContent className="max-h-[88dvh] overflow-y-auto sm:max-w-md">
            <DialogHeader>
              <DialogTitle className="text-left type-title1">{selectedMeal.name}</DialogTitle>
              <DialogDescription className="text-left">{selectedMeal.description || "Ingredientes y estimación nutricional de esta comida."}</DialogDescription>
            </DialogHeader>
            {selectedMealPhoto && <img src={fastImage(selectedMealPhoto, 960)} alt="" className="aspect-[4/3] w-full rounded-media object-cover" />}
            {selectedMealMacros && (
              <section className="surface-card p-4" aria-label="Estimación de macros de la comida">
                <p className="flex items-baseline gap-1.5">
                  <span className="type-figure text-[34px] leading-none tabular-nums">{fmt(selectedMealMacros.kcal)}</span>
                  <span className="type-title3 text-muted-foreground">kcal</span>
                </p>
                <dl className="mt-4 grid grid-cols-3 gap-4">
                  {([["Proteína", selectedMealMacros.protein], ["Hidratos", selectedMealMacros.carbs], ["Grasas", selectedMealMacros.fats]] as const).map(([label, value]) => (
                    <div key={label} className="flex flex-col">
                      <dt className="order-2 mt-0.5 type-footnote text-muted-foreground">{label}</dt>
                      <dd className="type-title3 tabular-nums">{value} g</dd>
                    </div>
                  ))}
                </dl>
              </section>
            )}
            {mealIngredients(selectedMeal).length > 0 ? (
              <section aria-labelledby="meal-ingredients-title">
                <h3 id="meal-ingredients-title" className="mb-2 type-section">Ingredientes</h3>
                <ul className="surface-card px-4">
                  {mealIngredients(selectedMeal).map((ingredient) => <li key={`${ingredient.food}-${ingredient.amount}`} className="flex min-h-12 items-center justify-between gap-4 sep-b last:border-0"><span className="type-body">{ingredient.food}</span><span className="shrink-0 type-footnote tabular-nums text-muted-foreground">{ingredient.amount}</span></li>)}
                </ul>
              </section>
            ) : <p className="type-footnote text-muted-foreground">Esta comida no tiene ingredientes detallados.</p>}
          </DialogContent>
        )}
      </Dialog>
    </div>
  );
};

export default MealsList;
