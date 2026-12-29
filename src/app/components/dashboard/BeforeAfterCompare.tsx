import { useRef, useState, useCallback, useMemo, type CSSProperties } from "react";
import { ChevronsLeftRight, ImageOff } from "lucide-react";
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from "@/shared/components/ui/dialog";
import { cn } from "@/shared/lib/utils";
import { ProgressInlineState } from "@/app/components/progress/ProgressInlineState";
import { evolutionLabel, photoPose } from "@/app/components/progress/progressPhotos";
import { hapticSelection } from "@/shared/lib/native";
import { skipAutoFocusOnTouch } from "@/app/components/user-core/skipAutoFocusOnTouch";

interface Photo {
  id: string;
  note?: string | null;
  photo_url: string;
  taken_at: string;
}

interface Props {
  photos: Photo[]; // sorted newest first
  signed: Map<string, string>;
  /** La foto que se estaba viendo; sin ella, la más nueva. */
  anchorId?: string;
  onClose: () => void;
}

const fmt = (d: string) =>
  new Date(d + "T00:00:00").toLocaleDateString("es-ES", { day: "numeric", month: "short", year: "numeric" });

/** «17 nov», para lo que no tiene sitio. */
const short = (d: string) => new Date(d + "T00:00:00").toLocaleDateString("es-ES", { day: "numeric", month: "short" });

type PhotoState = "ok" | "loading" | "failed";

/**
 * Una capa de la comparación: la foto, o un hueco compuesto si falta la URL o falla la carga.
 * El hueco lleva solo el icono (centrado en la parte visible de la capa): las etiquetas Antes y Después
 * ya están en las esquinas, y un texto repartido entre dos capas recortadas quedaría partido por la barra.
 */
const CompareLayer = ({
  src,
  state,
  alt,
  iconAt,
  overlay,
  style,
  onError,
}: {
  src?: string;
  state: PhotoState;
  alt: string;
  iconAt: number;
  overlay?: boolean;
  style?: CSSProperties;
  onError: (src: string) => void;
}) => {
  if (state === "ok" && src) {
    return (
      <img
        loading="lazy"
        decoding="async"
        src={src}
        alt={alt}
        draggable={false}
        onError={() => onError(src)}
        className="absolute inset-0 h-full w-full object-cover"
        style={style}
      />
    );
  }
  return (
    <div
      role="img"
      aria-label={`${alt}: ${state === "loading" ? "cargando foto" : "foto no disponible"}`}
      className={`absolute inset-0 ${overlay ? "bg-accent" : "bg-secondary"}`}
      style={style}
    >
      {state === "failed" && (
        <ImageOff
          className="absolute top-1/2 h-6 w-6 -translate-x-1/2 -translate-y-1/2 text-muted-foreground"
          style={{ left: `${iconAt}%` }}
          aria-hidden="true"
        />
      )}
    </div>
  );
};

/** Una foto contra cualquier otra: la que estabas viendo y la que elijas en la tira (`BeforeAfterView` en la app). */
const BeforeAfterCompare = ({ photos, signed, anchorId, onClose }: Props) => {
  const anchor = photos.find((p) => p.id === anchorId) ?? photos[0];
  // De entrada, la más antigua del mismo ángulo; si es ella misma, la más nueva.
  const [otherId, setOtherId] = useState(() => {
    const rest = photos.filter((p) => p.id !== anchor?.id), same = rest.filter((p) => photoPose(p.note) === photoPose(anchor?.note));
    const pool = same.length ? same : rest;
    const oldest = photos.filter((p) => photoPose(p.note) === photoPose(anchor?.note)).pop()?.id === anchor?.id;
    return (oldest ? pool[0] : pool[pool.length - 1])?.id;
  });
  const [pos, setPos] = useState(50);
  /** Fotos cuya carga falló (por URL firmada). */
  const [failed, setFailed] = useState<Set<string>>(new Set());
  const markFailed = useCallback((src: string) => setFailed((prev) => (prev.has(src) ? prev : new Set(prev).add(src))), []);
  const boxRef = useRef<HTMLDivElement>(null);
  const dragging = useRef(false);

  // Llegan de la más nueva a la más antigua: la de más atrás es el «antes».
  const at = [anchor?.id, otherId].map((id) => photos.findIndex((p) => p.id === id)).sort((a, b) => b - a);
  const before = photos[at[0]];
  const after = photos[at[1]];

  const weeks = useMemo(() => {
    if (!before || !after) return "";
    return evolutionLabel(before.taken_at, after.taken_at);
  }, [before, after]);

  const move = useCallback((clientX: number) => {
    const box = boxRef.current;
    if (!box) return;
    const r = box.getBoundingClientRect();
    setPos(Math.min(100, Math.max(0, ((clientX - r.left) / r.width) * 100)));
  }, []);

  const canCompare = photos.length >= 2 && before && after;
  const stateOf = (src?: string): PhotoState => (!src ? "loading" : failed.has(src) ? "failed" : "ok");
  const beforeSrc = before ? signed.get(before.photo_url) : undefined;
  const afterSrc = after ? signed.get(after.photo_url) : undefined;
  const beforeState = stateOf(beforeSrc);
  const afterState = stateOf(afterSrc);
  const nothingToShow = beforeState !== "ok" && afterState !== "ok";

  return (
    <Dialog open onOpenChange={(open) => { if (!open) onClose(); }}>
      <DialogContent className="sm:max-w-md" onOpenAutoFocus={skipAutoFocusOnTouch}>
        <DialogHeader>
          <DialogTitle>Antes y después</DialogTitle>
          <DialogDescription className={canCompare ? undefined : "sr-only"}>
            {canCompare ? `${weeks} · Arrastra la barra` : "Compara dos fotos de tu progreso"}
          </DialogDescription>
        </DialogHeader>

        {!canCompare ? (
          <ProgressInlineState
            inset
            icon={ImageOff}
            title="Faltan fotos"
            description="Haz otro escáner y podrás compararlos."
            className="py-8"
          />
        ) : (<>
        <div
          ref={boxRef}
          className="relative mx-auto aspect-[3/4] h-[45dvh] max-w-full cursor-ew-resize touch-none select-none overflow-hidden rounded-media bg-secondary"
          onPointerDown={(e) => { dragging.current = true; (e.target as Element).setPointerCapture?.(e.pointerId); move(e.clientX); }}
          onPointerMove={(e) => dragging.current && move(e.clientX)}
          onPointerUp={() => { dragging.current = false; }}
          onPointerCancel={() => { dragging.current = false; }}
        >
          {nothingToShow ? (
            <div className="absolute inset-0 flex flex-col items-center justify-center gap-1.5 text-muted-foreground">
              <ImageOff className="h-6 w-6" aria-hidden="true" />
              <span className="type-caption1">
                {beforeState === "loading" || afterState === "loading" ? "Cargando fotos…" : "Fotos no disponibles"}
              </span>
            </div>
          ) : (
            <>
              <CompareLayer src={afterSrc} state={afterState} alt="Después" iconAt={(100 + pos) / 2} onError={markFailed} />
              <CompareLayer
                src={beforeSrc}
                state={beforeState}
                alt="Antes"
                iconAt={pos / 2}
                overlay
                style={{ clipPath: `inset(0 ${100 - pos}% 0 0)` }}
                onError={markFailed}
              />
              <div className="absolute inset-y-0 w-0.5 -translate-x-1/2 bg-white" style={{ left: `${pos}%` }}>
                {/* La asa flota sobre la foto: lleva una sombra para separarse de fondos claros. */}
                <div className="absolute left-1/2 top-1/2 flex h-9 w-9 -translate-x-1/2 -translate-y-1/2 items-center justify-center rounded-full bg-white text-black shadow-[0_2px_12px_rgba(0,0,0,0.28)] ring-1 ring-black/10">
                  <ChevronsLeftRight className="h-5 w-5" aria-hidden="true" />
                </div>
              </div>
            </>
          )}
          <span className="absolute left-2 top-2 rounded-[6px] bg-black/55 px-2.5 py-1 type-caption1 font-semibold text-white backdrop-blur-md">Antes · {before && short(before.taken_at)}</span>
          <span className="absolute right-2 top-2 rounded-[6px] bg-black/55 px-2.5 py-1 type-caption1 font-semibold text-white backdrop-blur-md">Después · {after && short(after.taken_at)}</span>
        </div>

        <input
          type="range"
          min={0}
          max={100}
          value={pos}
          onChange={(e) => setPos(Number(e.target.value))}
          aria-label="Posición de la comparación"
          className="h-11 w-full accent-primary"
        />

        <div>
          <p className="mb-2.5 type-headline">Compárala con</p>
          <div className="-mx-1 flex gap-2 overflow-x-auto px-1 pb-1">
            {photos.filter((p) => p.id !== anchor?.id).map((p) => {
              const src = signed.get(p.photo_url), on = p.id === otherId;
              return (
                <button key={p.id} type="button" aria-pressed={on} aria-label={`Comparar con la foto del ${fmt(p.taken_at)}`} onClick={() => { void hapticSelection(); setOtherId(p.id); }} className="w-[66px] shrink-0 text-center">
                  <span className={cn("block h-[88px] overflow-hidden rounded-[12px] bg-secondary", on && "ring-[3px] ring-inset ring-[hsl(var(--brand))]")}>
                    {src && <img src={src} alt="" loading="lazy" decoding="async" className={cn("h-full w-full rounded-[12px] object-cover", on && "p-[3px]")} />}
                  </span>
                  <span className={cn("mt-1 block truncate type-caption1 tabular-nums", !on && "text-muted-foreground")}>{short(p.taken_at)}</span>
                </button>
              );
            })}
          </div>
        </div>
        </>)}
      </DialogContent>
    </Dialog>
  );
};

export default BeforeAfterCompare;
