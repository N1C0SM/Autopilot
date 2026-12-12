import { useEffect, useRef, useState } from "react";
import { supabase } from "@/shared/integrations/supabase/client";
import { ListGroup, ListRow } from "@/shared/components/ui/list";
import { Spinner } from "@/shared/components/ui/spinner";
import { toast } from "sonner";
import { Dialog, DialogContent, DialogTitle } from "@/shared/components/ui/dialog";
import { errorMessage } from "@/shared/lib/runtimeValues";
import { hapticNotify } from "@/shared/lib/native";
import { MEDIA_SOURCE, reloadLightMedia, type Appearance } from "@/shared/lib/exerciseLightMedia";

type Kind = "image" | "loop";
const LABEL: Record<Kind, { title: string; accept: string }> = {
  image: { title: "Miniatura", accept: "image/png,image/jpeg,image/webp,image/apng,.apng" },
  loop: { title: "Animación (GIF o APNG)", accept: "image/gif,image/apng,.apng,image/webp,image/png" },
};

/**
 * Admin → Biblioteca, ficha del ejercicio: la miniatura y la animación de cada apariencia (12-2026).
 * Se guardan en `exercise_media` (`source` 'modo-claro' / 'modo-oscuro', una fila por tipo) y el
 * archivo en `site-assets/exercise-images/<light|dark>/`. Sin versión, se ve la imagen de arriba.
 */
export const LightModeMedia = ({ exerciseId, mode }: { exerciseId: string; mode: Appearance }) => {
  const source = MEDIA_SOURCE[mode];
  const [urls, setUrls] = useState<Partial<Record<Kind, string>>>({});
  const [busy, setBusy] = useState<Kind | null>(null);
  const [preview, setPreview] = useState<Kind | null>(null);
  const bg = mode === "light" ? "bg-white" : "bg-black";
  const inputs = { image: useRef<HTMLInputElement>(null), loop: useRef<HTMLInputElement>(null) };

  useEffect(() => {
    let alive = true;
    (async () => {
      try {
        const { data } = await supabase.from("exercise_media").select("kind, url").eq("exercise_id", exerciseId).eq("source", source);
        if (!alive) return;
        const next: Partial<Record<Kind, string>> = {};
        for (const row of data ?? []) if (row.kind === "image" || row.kind === "loop") next[row.kind] = row.url;
        setUrls(next);
      } catch {
        // Sin red: el bloque se queda vacío y se puede subir igualmente.
      }
    })();
    return () => { alive = false; };
  }, [exerciseId, source]);

  const clear = (kind: Kind) =>
    supabase.from("exercise_media").delete().eq("exercise_id", exerciseId).eq("source", source).eq("kind", kind);

  const upload = async (kind: Kind, file: File) => {
    setBusy(kind);
    try {
      // Sin fondo blanco: el atleta queda sobre el fondo de la app (GIF → APNG transparente).
      const { removeWhiteBackground } = await import("@/shared/lib/removeBackground");
      const cleaned = await removeWhiteBackground(file).catch(() => file);
      const ext = (cleaned.name.split(".").pop() || "png").toLowerCase();
      // Nombre nuevo en cada subida: ninguna caché enseña la versión anterior.
      const path = `exercise-images/${mode}/${exerciseId}-${kind}-${Date.now()}.${ext}`;
      const type = ext === "apng" ? "image/apng" : ext === "gif" ? "image/gif" : ext === "webp" ? "image/webp" : "image/png";
      const { error: upErr } = await supabase.storage.from("site-assets").upload(path, cleaned, { contentType: type, upsert: true, cacheControl: "31536000" });
      if (upErr) throw upErr;
      const url = supabase.storage.from("site-assets").getPublicUrl(path).data.publicUrl;
      const { error: delErr } = await clear(kind);
      if (delErr) throw delErr;
      const { error: insErr } = await supabase.from("exercise_media").insert({
        exercise_id: exerciseId, kind, url, source, status: "approved",
      });
      if (insErr) throw insErr;
      setUrls((u) => ({ ...u, [kind]: url }));
      reloadLightMedia();
      void hapticNotify("success");
      toast.success(`${LABEL[kind].title} del modo ${mode === "light" ? "claro" : "oscuro"} guardada`);
    } catch (e) {
      toast.error(`No se pudo subir: ${errorMessage(e)}`);
    } finally {
      setBusy(null);
    }
  };

  const remove = async (kind: Kind) => {
    setBusy(kind);
    const { error } = await clear(kind);
    setBusy(null);
    if (error) { toast.error(`No se pudo quitar: ${errorMessage(error)}`); return; }
    setUrls((u) => ({ ...u, [kind]: undefined }));
    reloadLightMedia();
  };

  return (
    <section>
      <h3 className="type-group-header px-4 pb-1.5">{mode === "light" ? "Modo claro" : "Modo oscuro"}</h3>
      <p className="px-4 pb-2 type-footnote text-muted-foreground">
        Opcional. Se ve solo con la apariencia {mode === "light" ? "clara" : "oscura"}; si no hay, se usa la imagen de arriba.
      </p>
      <ListGroup inset>
        {(["image", "loop"] as Kind[]).map((kind) => (
          <div key={kind}>
            <input
              ref={inputs[kind]}
              type="file"
              accept={LABEL[kind].accept}
              className="hidden"
              onChange={(e) => {
                const f = e.target.files?.[0];
                if (f) void upload(kind, f);
                e.target.value = "";
              }}
            />
            {urls[kind] && (
              <ListRow
                leading={<img src={urls[kind]} alt="" className={`h-10 w-10 rounded-[10px] object-contain ${bg}`} />}
                title={`Ver ${LABEL[kind].title.toLowerCase()}`}
                onClick={() => setPreview(kind)}
              />
            )}
            <ListRow
              title={<span className="text-primary">{urls[kind] ? `Cambiar ${LABEL[kind].title.toLowerCase()}` : `Subir ${LABEL[kind].title.toLowerCase()}`}</span>}
              trailing={busy === kind ? <Spinner size="sm" /> : undefined}
              disabled={busy !== null}
              onClick={() => inputs[kind].current?.click()}
            />
            {urls[kind] && (
              <ListRow
                title={<span className="text-destructive">Quitar {LABEL[kind].title.toLowerCase()}</span>}
                disabled={busy !== null}
                onClick={() => void remove(kind)}
              />
            )}
          </div>
        ))}
      </ListGroup>
      <Dialog open={preview !== null} onOpenChange={(o) => !o && setPreview(null)}>
        <DialogContent className="max-w-lg">
          <DialogTitle>{preview ? `${LABEL[preview].title} · modo ${mode === "light" ? "claro" : "oscuro"}` : ""}</DialogTitle>
          {preview && urls[preview] && (
            <img src={urls[preview]} alt={`${LABEL[preview].title} del modo ${mode === "light" ? "claro" : "oscuro"}`} className={`aspect-square w-full rounded-[22px] object-contain ${bg}`} />
          )}
        </DialogContent>
      </Dialog>
    </section>
  );
};
