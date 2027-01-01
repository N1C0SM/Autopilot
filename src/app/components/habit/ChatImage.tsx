import { useEffect, useState } from "react";
import { loadImage } from "@/shared/lib/groupChat";

/** La imagen de un mensaje (`ChatImage` en la app): guarda su sitio mientras llega. */
export default function ChatImage({ id, ratio, className }: { id: string; ratio?: number | null; className?: string }) {
  const [url, setUrl] = useState<string | null>();
  useEffect(() => { let on = true; void loadImage(id).then((value) => { if (on) setUrl(value); }); return () => { on = false; }; }, [id]);
  return (
    <span className={`flex items-center justify-center overflow-hidden rounded-[18px] bg-secondary ${className ?? "w-56"}`} style={{ aspectRatio: ratio || 0.8 }}>
      {url ? <img src={url} alt="Imagen" className="h-full w-full object-cover animate-in fade-in" /> : url === null ? <span className="px-4 text-center type-footnote text-muted-foreground">No se ha podido cargar</span> : null}
    </span>
  );
}
