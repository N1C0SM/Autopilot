import { useEffect, useState } from "react";
import { supabase } from "@/shared/integrations/supabase/client";
import { cn } from "@/shared/lib/utils";
import { hapticSelection } from "@/shared/lib/native";
import { LIGHT_MEDIA_SOURCE, DARK_MEDIA_SOURCE, PLAIN_MEDIA_SOURCE } from "@/shared/lib/exerciseLightMedia";
import { LightModeMedia } from "@/app/components/admin-library/LightModeMedia";
import { PlainMedia } from "@/app/components/admin-library/PlainMedia";

type Option = "plain" | "theme";

/**
 * Admin → Ejercicios: las dos formas de vestir un ejercicio (12-2026).
 * - «Una versión»: una imagen transparente (la miniatura de arriba) + un GIF/APNG que se ve
 *   igual en claro y oscuro.
 * - «Claro y oscuro»: una miniatura y una animación para cada apariencia (2 imágenes + 2 GIF).
 * Cambiar de pestaña no borra nada; cada opción guarda sus medios por separado.
 */
export const ExerciseMediaOptions = ({ exerciseId }: { exerciseId: string }) => {
  const [option, setOption] = useState<Option>("plain");

  useEffect(() => {
    let alive = true;
    (async () => {
      try {
        const { data } = await supabase
          .from("exercise_media")
          .select("source")
          .eq("exercise_id", exerciseId);
        if (!alive) return;
        const sources = new Set((data ?? []).map((row) => (row as { source: string }).source));
        const hasTheme = sources.has(LIGHT_MEDIA_SOURCE) || sources.has(DARK_MEDIA_SOURCE);
        setOption(sources.has(PLAIN_MEDIA_SOURCE) || !hasTheme ? "plain" : "theme");
      } catch {
        // Sin red se queda en «una versión».
      }
    })();
    return () => { alive = false; };
  }, [exerciseId]);

  return (
    <div className="space-y-3">
      <div className="flex gap-2 px-4" role="tablist" aria-label="Forma de vestir el ejercicio">
        {([
          ["plain", "Una versión"],
          ["theme", "Claro y oscuro"],
        ] as const).map(([value, label]) => {
          const active = option === value;
          return (
            <button
              key={value}
              type="button"
              role="tab"
              aria-selected={active}
              onClick={() => { void hapticSelection(); setOption(value); }}
              className={cn(
                "min-h-11 flex-1 rounded-full px-4 type-subhead font-semibold transition-colors",
                active ? "bg-primary text-primary-foreground" : "bg-secondary text-foreground active:opacity-70",
              )}
            >
              {label}
            </button>
          );
        })}
      </div>

      {option === "plain" ? (
        <PlainMedia exerciseId={exerciseId} />
      ) : (
        <>
          <p className="px-4 type-footnote text-muted-foreground">
            La imagen de arriba es la de reserva. Si subes la versión de cada apariencia, manda la de la apariencia activa.
          </p>
          <LightModeMedia exerciseId={exerciseId} mode="dark" />
          <LightModeMedia exerciseId={exerciseId} mode="light" />
        </>
      )}
    </div>
  );
};

export default ExerciseMediaOptions;
