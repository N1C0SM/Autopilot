import { useRef, useState } from "react";
import { toast } from "sonner";
import { supabase } from "@/shared/integrations/supabase/client";
import { Button } from "@/shared/components/ui/button";
import { Progress } from "@/shared/components/ui/progress";
import { hapticTap } from "@/shared/lib/native";
import { gymVisualRef, GYM_VISUAL_FOLDER } from "@/shared/lib/gymVisual";

type Row = { id: string; source_ref: string | null; image_url: string | null };

/** Carpeta del bucket (`list` no admite la barra final). */
const FOLDER = GYM_VISUAL_FOLDER.replace(/\/$/, "");

/**
 * Cada subida va a un nombre nuevo (`0001-<marca>.apng`): así la URL cambia y la animación
 * recién subida sustituye de verdad a la anterior en todas las cachés (los archivos se sirven
 * con un año de caché). Las versiones viejas del mismo ejercicio se borran después.
 */
const purgeOldVersions = async (fresh: Map<string, string>) => {
  const bucket = supabase.storage.from("site-assets");
  const stale: string[] = [];
  for (let offset = 0; offset < 2000; offset += 100) {
    const { data, error } = await bucket.list(FOLDER, { limit: 100, offset });
    if (error || !data?.length) break;
    for (const object of data) {
      const ref = /^(\d{4})/.exec(object.name)?.[1];
      if (ref && fresh.has(ref) && `${GYM_VISUAL_FOLDER}${object.name}` !== fresh.get(ref)) stale.push(`${GYM_VISUAL_FOLDER}${object.name}`);
    }
    if (data.length < 100) break;
  }
  if (stale.length) await bucket.remove(stale);
};

/**
 * Admin → Biblioteca: animaciones de Gym Visual con licencia (en el dorado de la marca). Se elige la
 * carpeta y cada archivo `0001-xxxx.gif` va al ejercicio importado con ese `source_ref`: se sube a
 * `site-assets/exercise-images/gymvisual/` y pasa a ser su imagen (animada).
 * Los ejercicios que no salen del catálogo base no se tocan.
 */
export default function GymVisualImport({ onChanged }: { onChanged: () => void }) {
  const input = useRef<HTMLInputElement>(null);
  const cancel = useRef(false);
  const [progress, setProgress] = useState<{ done: number; total: number; errors: number } | null>(null);

  const start = async (files: FileList | null) => {
    if (!files?.length) return;
    void hapticTap();
    const byRef = new Map<string, File>();
    for (const file of Array.from(files)) {
      const ref = gymVisualRef(file.name);
      // Mejor la animación (GIF/APNG) que la foto fija si llegan las dos.
      if (ref && (!byRef.has(ref) || /\.(gif|png|apng)$/i.test(file.name))) byRef.set(ref, file);
    }
    const { data, error } = await supabase.from("exercises").select("id, source_ref, image_url").eq("source", "exercises-dataset").not("source_ref", "is", null);
    if (error) { toast.error("No se pudo leer la biblioteca"); return; }
    const queue = ((data ?? []) as Row[]).filter((row) => row.source_ref && byRef.has(row.source_ref.padStart(4, "0")));
    if (!queue.length) { toast.error("Ningún archivo coincide con los ejercicios importados del catálogo base"); return; }
    cancel.current = false;
    let errors = 0;
    const fresh = new Map<string, string>();
    setProgress({ done: 0, total: queue.length, errors });
    for (let i = 0; i < queue.length && !cancel.current; i++) {
      const row = queue[i];
      const ref = row.source_ref!.padStart(4, "0");
      const file = byRef.get(ref)!;
      try {
        // Sin fondo blanco: el atleta queda sobre el fondo de la app (GIF → APNG transparente).
        const { removeWhiteBackground } = await import("@/shared/lib/removeBackground");
        const cleaned = await removeWhiteBackground(file).catch(() => file);
        const ext = (cleaned.name.split(".").pop() || "gif").toLowerCase();
        const path = `${GYM_VISUAL_FOLDER}${ref}-${Date.now().toString(36)}.${ext}`;
        const type = ext === "gif" ? "image/gif" : ext === "apng" ? "image/apng" : ext === "png" ? "image/png" : "image/jpeg";
        const up = await supabase.storage.from("site-assets").upload(path, cleaned, { contentType: type, upsert: false, cacheControl: "31536000" });
        if (up.error) { errors++; } else {
          const url = supabase.storage.from("site-assets").getPublicUrl(path).data.publicUrl;
          const { error: updErr } = await supabase.from("exercises").update({ image_url: url }).eq("id", row.id);
          if (updErr) errors++;
          else fresh.set(ref, path);
        }
      } catch {
        errors++;
      }
      setProgress({ done: i + 1, total: queue.length, errors });
    }
    await purgeOldVersions(fresh);
    setProgress(null);
    onChanged();
    toast.success(`${queue.length - errors} animaciones cargadas${errors ? ` · ${errors} con error` : ""}`);
    if (input.current) input.current.value = "";
  };

  return (
    <section aria-labelledby="gymvisual-title" className="space-y-3 rounded-[22px] bg-card p-5">
      <h2 id="gymvisual-title" className="type-headline">Animaciones de Gym Visual</h2>
      <p className="type-footnote text-muted-foreground">
        Con licencia. Elige la carpeta con las animaciones en dorado (0001-xxxx.gif…): cada una va al ejercicio del catálogo base con ese número y sustituye su imagen. El GIF de vista previa del catálogo es un fundido entre dos posturas (la pose anterior queda translúcida): no sirve como animación.
      </p>
      {progress && (
        <div className="space-y-2">
          <p className="type-footnote text-muted-foreground" role="status">Subiendo {progress.done} de {progress.total}{progress.errors ? ` · ${progress.errors} con error` : ""}</p>
          <Progress value={(progress.done / Math.max(progress.total, 1)) * 100} aria-label="Progreso de la subida" />
        </div>
      )}
      <input ref={input} type="file" multiple accept="image/gif,image/png,image/apng,image/jpeg" className="hidden"
        {...{ webkitdirectory: "" }} onChange={(e) => void start(e.target.files)} />
      <div className="flex flex-wrap gap-2">
        {progress ? (
          <Button type="button" size="sm" variant="secondary" onClick={() => { void hapticTap(); cancel.current = true; }}>Parar</Button>
        ) : (
          <Button type="button" size="sm" variant="secondary" onClick={() => { void hapticTap(); input.current?.click(); }}>Elegir carpeta</Button>
        )}
      </div>
    </section>
  );
}
