import { useEffect, useRef, useState } from "react";
import { supabase } from "@/shared/integrations/supabase/client";
import { ListGroup, ListRow } from "@/shared/components/ui/list";
import { Spinner } from "@/shared/components/ui/spinner";
import { toast } from "sonner";
import { Dialog, DialogContent, DialogTitle } from "@/shared/components/ui/dialog";
import { errorMessage } from "@/shared/lib/runtimeValues";
import { hapticNotify } from "@/shared/lib/native";
import { PLAIN_MEDIA_SOURCE, reloadLightMedia } from "@/shared/lib/exerciseLightMedia";

const ACCEPT = "image/gif,image/apng,.apng,image/webp,image/png";

/**
 * Admin → Ejercicios, versión única: una imagen transparente (la de arriba, `exercises.image_url`)
 * y un GIF/APNG que se ve igual en modo claro y oscuro. El GIF vive en `exercise_media` con
 * `source = 'transparente'`; la web y la app lo usan como animación de la ficha en las dos apariencias.
 */
export const PlainMedia = ({ exerciseId }: { exerciseId: string }) => {
  const [url, setUrl] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [preview, setPreview] = useState(false);
  const input = useRef<HTMLInputElement>(null);

  useEffect(() => {
    let alive = true;
    (async () => {
      try {
        const { data } = await supabase
          .from("exercise_media")
          .select("url")
          .eq("exercise_id", exerciseId)
          .eq("source", PLAIN_MEDIA_SOURCE)
          .eq("kind", "loop")
          .limit(1);
        if (alive) setUrl((data?.[0] as { url?: string } | undefined)?.url ?? null);
      } catch {
        // Sin red: el bloque se queda vacío y se puede subir igualmente.
      }
    })();
    return () => { alive = false; };
  }, [exerciseId]);

  const clear = () =>
    supabase.from("exercise_media").delete().eq("exercise_id", exerciseId).eq("source", PLAIN_MEDIA_SOURCE).eq("kind", "loop");

  const upload = async (file: File) => {
    setBusy(true);
    try {
      // Sin fondo blanco: el atleta queda sobre el fondo del tema (GIF → APNG transparente).
      const { removeWhiteBackground } = await import("@/shared/lib/removeBackground");
      const cleaned = await removeWhiteBackground(file).catch(() => file);
      const ext = (cleaned.name.split(".").pop() || "png").toLowerCase();
      // Nombre nuevo en cada subida: ninguna caché enseña la versión anterior.
      const path = `exercise-images/transparente/${exerciseId}-loop-${Date.now()}.${ext}`;
      const type = ext === "apng" ? "image/apng" : ext === "gif" ? "image/gif" : ext === "webp" ? "image/webp" : "image/png";
      const { error: upErr } = await supabase.storage.from("site-assets").upload(path, cleaned, { contentType: type, upsert: true, cacheControl: "31536000" });
      if (upErr) throw upErr;
      const next = supabase.storage.from("site-assets").getPublicUrl(path).data.publicUrl;
      const { error: delErr } = await clear();
      if (delErr) throw delErr;
      const { error: insErr } = await supabase.from("exercise_media").insert({
        exercise_id: exerciseId, kind: "loop", url: next, source: PLAIN_MEDIA_SOURCE, status: "approved",
      });
      if (insErr) throw insErr;
      setUrl(next);
      reloadLightMedia();
      void hapticNotify("success");
      toast.success("Animación de la versión única guardada");
    } catch (e) {
      toast.error(`No se pudo subir: ${errorMessage(e)}`);
    } finally {
      setBusy(false);
    }
  };

  const remove = async () => {
    setBusy(true);
    const { error } = await clear();
    setBusy(false);
    if (error) { toast.error(`No se pudo quitar: ${errorMessage(error)}`); return; }
    setUrl(null);
    reloadLightMedia();
  };

  return (
    <section>
      <h3 className="type-group-header px-4 pb-1.5">Versión única</h3>
      <p className="px-4 pb-2 type-footnote text-muted-foreground">
        La imagen de arriba es la miniatura. Aquí subes el GIF o APNG transparente; se ve igual con la apariencia clara y la oscura.
      </p>
      <input
        ref={input}
        type="file"
        accept={ACCEPT}
        className="hidden"
        onChange={(e) => {
          const f = e.target.files?.[0];
          if (f) void upload(f);
          e.target.value = "";
        }}
      />
      <ListGroup inset>
        {url && (
          <ListRow
            leading={<img src={url} alt="" className="h-10 w-10 rounded-[10px] bg-background object-contain" />}
            title="Ver la animación"
            onClick={() => setPreview(true)}
          />
        )}
        <ListRow
          title={<span className="text-primary">{url ? "Cambiar animación (GIF o APNG)" : "Subir animación (GIF o APNG)"}</span>}
          trailing={busy ? <Spinner size="sm" /> : undefined}
          disabled={busy}
          onClick={() => input.current?.click()}
        />
        {url && (
          <ListRow
            title={<span className="text-destructive">Quitar animación</span>}
            disabled={busy}
            onClick={() => void remove()}
          />
        )}
      </ListGroup>
      <Dialog open={preview} onOpenChange={setPreview}>
        <DialogContent className="max-w-lg">
          <DialogTitle>Animación de la versión única</DialogTitle>
          {url && <img src={url} alt="Animación del ejercicio" className="aspect-square w-full rounded-[22px] bg-background object-contain" />}
        </DialogContent>
      </Dialog>
    </section>
  );
};

export default PlainMedia;
