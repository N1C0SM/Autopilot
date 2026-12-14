import { useEffect, useState } from "react";
import { supabase } from "@/shared/integrations/supabase/client";
import { fastImage, HERO_SIDE } from "@/shared/lib/fastImage";

/**
 * Foto de cada ejercicio por nombre (biblioteca de ejercicios), a tamaño de portada. Las
 * miniaturas la piden a su tamaño (`ExerciseThumb`, o `fastImage(url, THUMB_SIDE)`). Es decoración:
 * si falla la consulta, las pantallas se quedan sin foto en vez de avisar.
 */
/** Última foto conocida de cada ejercicio (como el iPhone): si un ejercicio con historial se borra de la
 * biblioteca o no hay conexión, su miniatura se conserva. Solo URLs públicas de la biblioteca. */
const STORE = "ap:exercise-images-v1";
function readStore(): Record<string, string> {
  try { return JSON.parse(localStorage.getItem(STORE) ?? "{}") ?? {}; } catch { return {}; }
}
function pick(map: Record<string, string>, names: string[]): Record<string, string> {
  const out: Record<string, string> = {};
  for (const n of names) if (map[n]) out[n] = map[n];
  return out;
}

export function useExerciseImages(names: string[]): Record<string, string> {
  const key = [...new Set(names.filter(Boolean))].sort().join("\n");
  const [images, setImages] = useState<Record<string, string>>(() => (key ? pick(readStore(), key.split("\n")) : {}));

  useEffect(() => {
    if (!key) { setImages({}); return; }
    const list = key.split("\n");
    let alive = true;
    setImages(pick(readStore(), list));
    (async () => {
      try {
        const { data, error } = await supabase.from("exercises").select("name, image_url").in("name", list);
        if (!alive || error) return;
        const fresh: Record<string, string> = {};
        for (const row of data ?? []) if (row.image_url) fresh[row.name] = fastImage(row.image_url, HERO_SIDE);
        const stored = readStore();
        const merged = { ...stored, ...fresh };
        try { localStorage.setItem(STORE, JSON.stringify(merged)); } catch { /* sin almacenamiento */ }
        setImages(pick(merged, list));
      } catch { /* sin conexión: se quedan las últimas conocidas */ }
    })();
    return () => { alive = false; };
  }, [key]);

  return images;
}
