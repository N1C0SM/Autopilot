import { useEffect, useState, type ReactNode } from "react";
import { Check } from "lucide-react";
import { supabase } from "@/shared/integrations/supabase/client";
import { Button } from "@/shared/components/ui/button";
import { DialogDescription, DialogHeader, DialogTitle } from "@/shared/components/ui/dialog";
import { FoodPicker } from "@/app/components/FoodPicker";
import { Spinner } from "@/shared/components/ui/spinner";
import { COOKING, FOOD_COPY, FOOD_LIKES, MEAL_COUNTS, MIN_LIKES, readAllergies, readCount, readLikes, writeLikes } from "@/shared/lib/foodPrefs";
import { hapticImpact, hapticSelection } from "@/shared/lib/native";
import { cn } from "@/shared/lib/utils";

/** Invitación y título de la hoja (`NutritionSetupView.title` / `.detail` en la app). */
export const NUTRITION_SETUP_COPY = {
  title: "Tus comidas, hechas para ti",
  detail: "Cuatro preguntas y te preparamos las comidas de cada día, ajustadas a tus macros.",
} as const;

/** Bloque del cuestionario: título en Title 3 (solo la primera en mayúscula) y su contenido. */
const Group = ({ title, children }: { title: string; children: ReactNode }) => (
  <section className="space-y-3">
    <h3 className="type-title3">{title}</h3>
    {children}
  </section>
);

/**
 * Onboarding de comidas de Plus. El onboarding general ya no pregunta por comidas (el plan
 * Gratis no las incluye): se piden aquí, la primera vez que alguien con Plus abre Nutrición.
 * Guarda las mismas columnas que antes (`nutrition_preferences`, `allergies`, `availability`).
 * Igual que `NutritionSetupView` en la app: titular, cuatro bloques en Title 3 y una acción dorada.
 */
export default function NutritionSetup({ userId, onDone }: { userId: string; onDone: () => void }) {
  const [meals, setMeals] = useState<number>(3);
  const [cooking, setCooking] = useState<string>("normal");
  const [likes, setLikes] = useState<string[]>([]);
  /** `null` hasta leerlas: sin leerlas y sin tocarlas no se escriben, para no borrar las que ya había. */
  const [allergies, setAllergies] = useState<string[] | null>(null);
  const [saving, setSaving] = useState(false);
  const [failed, setFailed] = useState(false);

  useEffect(() => {
    let alive = true;
    void supabase.from("onboarding").select("nutrition_preferences, allergies").eq("user_id", userId).maybeSingle().then(({ data, error }) => {
      if (!alive || error) return;
      const prefs = data?.nutrition_preferences ?? "";
      const stored = readLikes(prefs);
      const count = readCount(prefs);
      if (count) setMeals(count);
      const known = COOKING.find((o) => prefs.includes(`Cocina: ${o.l}`));
      if (known) setCooking(known.v);
      if (stored.length) setLikes((now) => (now.length ? now : stored));
      setAllergies((now) => now ?? readAllergies(data?.allergies ?? "", "Le gusta: "));
    });
    return () => { alive = false; };
  }, [userId]);

  const save = async () => {
    void hapticImpact();
    setSaving(true);
    setFailed(false);
    const cookingLabel = COOKING.find((o) => o.v === cooking)?.l ?? cooking;
    const nutrition = writeLikes(`${meals} comidas al día · Cocina: ${cookingLabel}`, likes);
    const { data: current } = await supabase.from("onboarding").select("availability").eq("user_id", userId).maybeSingle();
    const availability = { ...((current?.availability as Record<string, unknown> | null) ?? {}), meals_per_day: meals, cooking };
    const { error } = await supabase.from("onboarding").update({
      nutrition_preferences: nutrition,
      ...(allergies ? { allergies: allergies.join(", ") } : {}),
      availability,
    }).eq("user_id", userId);
    setSaving(false);
    if (error) { setFailed(true); return; }
    onDone();
  };

  return (
    // Va dentro de su hoja: las preguntas se desplazan y la acción se queda siempre a mano, abajo.
    <div className="space-y-7">
      <DialogHeader className="px-0 pr-10 text-left">
        <DialogTitle className="type-title1">{NUTRITION_SETUP_COPY.title}</DialogTitle>
        <DialogDescription>{NUTRITION_SETUP_COPY.detail}</DialogDescription>
      </DialogHeader>

      <Group title="Comidas al día">
        <div role="radiogroup" aria-label="Comidas al día" className="grid grid-cols-4 gap-2">
          {MEAL_COUNTS.map((n) => (
            <button key={n} type="button" role="radio" aria-checked={meals === n}
              onClick={() => { void hapticSelection(); setMeals(n); }}
              className={cn("h-[46px] rounded-full type-headline tabular-nums transition-colors active:scale-[0.97]", meals === n ? "bg-foreground text-background" : "bg-card")}>
              {n}
            </button>
          ))}
        </div>
      </Group>

      <Group title="¿Te gusta cocinar?">
        <div role="radiogroup" aria-label="¿Te gusta cocinar?" className="overflow-hidden rounded-card bg-card">
          {COOKING.map((o) => {
            const on = o.v === cooking;
            return (
              <button key={o.v} type="button" role="radio" aria-checked={on}
                onClick={() => { void hapticSelection(); setCooking(o.v); }}
                className="group/row flex min-h-[56px] w-full items-center gap-3 pl-4 text-left transition-colors active:bg-accent">
                <span className="flex min-h-[56px] min-w-0 flex-1 items-center gap-3 py-3 pr-4 group-[:not(:last-child)]/row:sep-b">
                  <span className="min-w-0 flex-1">
                    <span className="block type-headline">{o.l}</span>
                    <span className="mt-0.5 block type-subhead text-muted-foreground">{o.d}</span>
                  </span>
                  <Check aria-hidden="true" strokeWidth={2.75} className={cn("h-5 w-5 shrink-0 text-primary", on ? "opacity-100" : "opacity-0")} />
                </span>
              </button>
            );
          })}
        </div>
      </Group>

      <Group title="¿Qué te gusta comer?">
        <FoodPicker options={FOOD_LIKES} value={likes} onChange={setLikes} placeholder={FOOD_COPY.likesPlaceholder} note={FOOD_COPY.likesNote} />
      </Group>
      <Group title="¿Tienes alergias?">
        <FoodPicker value={allergies ?? []} onChange={setAllergies} placeholder={FOOD_COPY.allergiesPlaceholder} />
      </Group>

      <div className="sticky bottom-0 -mx-5 space-y-2 bg-background px-5 pb-[max(1rem,var(--safe-bottom))] pt-3 sm:-mx-6 sm:px-6">
      {failed && <p role="alert" className="type-footnote text-destructive">No se pudo guardar. Revisa tu conexión e inténtalo otra vez.</p>}
      <Button variant="hero" size="lg" className="w-full" onClick={() => void save()} disabled={saving || likes.length < MIN_LIKES}>
        {saving && <Spinner size="sm" className="mr-2 text-primary-foreground" label="Guardando" />}
        {likes.length < MIN_LIKES ? FOOD_COPY.minimum : "Preparar mis comidas"}
      </Button>
      </div>
    </div>
  );
}
