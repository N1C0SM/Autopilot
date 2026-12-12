import { useEffect, useRef, useState } from "react";
import { toast } from "sonner";
import { supabase } from "@/shared/integrations/supabase/client";
import { Button } from "@/shared/components/ui/button";
import { Progress } from "@/shared/components/ui/progress";
import { hapticTap } from "@/shared/lib/native";
import { gymVisualRef } from "@/shared/lib/gymVisual";
import { MEDIA_SOURCE, reloadLightMedia, type Appearance } from "@/shared/lib/exerciseLightMedia";

type Kind = "image" | "loop";
type Item = { mode: Appearance; kind: Kind; ref: string; file: File };
type Counts = Record<Appearance, Record<Kind, number>>;

const empty = (): Counts => ({ light: { image: 0, loop: 0 }, dark: { image: 0, loop: 0 } });
const FOLDERS: { mode: Appearance; title: string; folder: string }[] = [
  { mode: "light", title: "Modo claro", folder: "fondo_claro" },
  { mode: "dark", title: "Modo oscuro", folder: "fondo_oscuro" },
];

/** Carpeta y tipo de un archivo por su ruta: fondo_blanco|fondo_negro / imagenes|gifs (o por extensión). */
export function classifyThemeFile(path: string): { mode: Appearance; kind: Kind } | null {
  const p = path.toLowerCase();
  const mode: Appearance | null = /fondo[_ -]?(blanco|claro)|modo[_ -]?claro|(^|\/)claro(\/|$)|(^|\/)light(\/|$)/.test(p) ? "light"
    : /fondo[_ -]?(negro|oscuro)|modo[_ -]?oscuro|(^|\/)oscuro(\/|$)|(^|\/)dark(\/|$)/.test(p) ? "dark" : null;
  if (!mode) return null;
  const kind: Kind | null = /(^|\/)gifs?(\/|$)/.test(p) || /\.(gif|apng)$/.test(p) ? "loop"
    : /(^|\/)(imagenes|images|miniaturas)(\/|$)/.test(p) || /\.(jpe?g|png|webp)$/.test(p) ? "image" : null;
  return kind ? { mode, kind } : null;
}

/**
 * Admin → Biblioteca: fotos y GIF por apariencia, POR CARPETAS (12-2026). Se elige la carpeta `fondos`
 * (o solo `fondo_blanco` / `fondo_negro`): `fondo_blanco` → modo claro, `fondo_negro` → modo oscuro;
 * `imagenes` → miniatura, `gifs` → animación. Cada `0001-xxxx.jpg|gif` va al ejercicio del catálogo base
 * con ese número (`exercise_media`, como el bloque de cada ficha) y sustituye la anterior de ese tipo.
 */
export default function ThemeFolderImport() {
  const input = useRef<HTMLInputElement>(null);
  const cancel = useRef(false);
  const [counts, setCounts] = useState<Counts>(empty);
  const [progress, setProgress] = useState<{ done: number; total: number; errors: number } | null>(null);

  const refresh = async () => {
    try {
      const { data } = await supabase.from("exercise_media").select("kind, source").in("source", [MEDIA_SOURCE.light, MEDIA_SOURCE.dark]);
      const next = empty();
      for (const row of data ?? []) {
        const mode: Appearance | null = row.source === MEDIA_SOURCE.light ? "light" : row.source === MEDIA_SOURCE.dark ? "dark" : null;
        if (mode && (row.kind === "image" || row.kind === "loop")) next[mode][row.kind as Kind]++;
      }
      setCounts(next);
    } catch {
      // Sin red: los contadores se quedan como estaban.
    }
  };
  useEffect(() => { void refresh(); }, []);

  const start = async (files: FileList | null) => {
    if (!files?.length) return;
    void hapticTap();
    const items = new Map<string, Item>();
    for (const file of Array.from(files)) {
      const path = (file as File & { webkitRelativePath?: string }).webkitRelativePath || file.name;
      const kind = classifyThemeFile(path);
      const ref = gymVisualRef(file.name);
      if (kind && ref) items.set(`${kind.mode}-${kind.kind}-${ref}`, { ...kind, ref, file });
    }
    const { data, error } = await supabase.from("exercises").select("id, source_ref").not("source_ref", "is", null);
    if (error) { toast.error("No se pudo leer la biblioteca"); return; }
    const idByRef = new Map<string, string>();
    for (const row of (data ?? []) as { id: string; source_ref: string | null }[]) if (row.source_ref) idByRef.set(row.source_ref.padStart(4, "0"), row.id);
    const queue = [...items.values()].filter((it) => idByRef.has(it.ref));
    if (!queue.length) { toast.error("Ningún archivo de fondo_claro/fondo_oscuro coincide con los ejercicios de la biblioteca"); return; }
    cancel.current = false;
    let errors = 0;
    setProgress({ done: 0, total: queue.length, errors });
    for (let i = 0; i < queue.length && !cancel.current; i++) {
      const it = queue[i];
      const exerciseId = idByRef.get(it.ref)!;
      try {
        // Sin fondo blanco: el atleta queda sobre el fondo de la app (GIF → APNG transparente).
        const { removeWhiteBackground } = await import("@/shared/lib/removeBackground");
        const cleaned = await removeWhiteBackground(it.file).catch(() => it.file);
        const ext = (cleaned.name.split(".").pop() || "jpg").toLowerCase();
        // Nombre nuevo en cada subida: ninguna caché enseña la versión anterior.
        const path = `exercise-images/${it.mode}/${it.ref}-${it.kind}-${Date.now()}.${ext}`;
        const type = ext === "gif" ? "image/gif" : ext === "apng" ? "image/apng" : ext === "png" ? "image/png" : ext === "webp" ? "image/webp" : "image/jpeg";
        const up = await supabase.storage.from("site-assets").upload(path, cleaned, { contentType: type, upsert: true, cacheControl: "31536000" });
        if (up.error) throw up.error;
        const url = supabase.storage.from("site-assets").getPublicUrl(path).data.publicUrl;
        const source = MEDIA_SOURCE[it.mode];
        const del = await supabase.from("exercise_media").delete().eq("exercise_id", exerciseId).eq("source", source).eq("kind", it.kind);
        if (del.error) throw del.error;
        const ins = await supabase.from("exercise_media").insert({ exercise_id: exerciseId, kind: it.kind, url, source, status: "approved" });
        if (ins.error) throw ins.error;
      } catch {
        errors++;
      }
      setProgress({ done: i + 1, total: queue.length, errors });
    }
    setProgress(null);
    reloadLightMedia();
    void refresh();
    toast.success(`${queue.length - errors} archivos colocados${errors ? ` · ${errors} con error` : ""}`);
    if (input.current) input.current.value = "";
  };

  return (
    <section aria-labelledby="theme-folders-title" className="space-y-3 rounded-[22px] bg-card p-5">
      <h2 id="theme-folders-title" className="type-headline">Fotos y GIF por apariencia</h2>
      <p className="type-footnote text-muted-foreground">
        Elige la carpeta «fondos» (o solo una de dentro). fondo_claro (o fondo_blanco) va al modo claro y fondo_oscuro (o fondo_negro) al oscuro; imagenes son las miniaturas y gifs las animaciones. Cada 0001-xxxx va al ejercicio con ese número.
      </p>
      <ul className="grid gap-2 sm:grid-cols-2" aria-label="Carpetas">
        {FOLDERS.map((f) => (
          <li key={f.mode} className="rounded-[16px] bg-secondary px-4 py-3">
            <p className="type-subhead font-semibold">{f.title} <span className="type-footnote font-normal text-muted-foreground">· {f.folder}</span></p>
            <p className="mt-1 type-footnote text-muted-foreground">imagenes: {counts[f.mode].image} · gifs: {counts[f.mode].loop}</p>
          </li>
        ))}
      </ul>
      {progress && (
        <div className="space-y-2">
          <p className="type-footnote text-muted-foreground" role="status">Subiendo {progress.done} de {progress.total}{progress.errors ? ` · ${progress.errors} con error` : ""}</p>
          <Progress value={(progress.done / Math.max(progress.total, 1)) * 100} aria-label="Progreso de la subida" />
        </div>
      )}
      <input ref={input} type="file" multiple accept="image/gif,image/png,image/apng,image/jpeg,image/webp" className="hidden"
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
