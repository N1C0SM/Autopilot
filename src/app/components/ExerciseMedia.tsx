import { memo, useState } from "react";
import { Check, Pause, Play } from "lucide-react";
import VideoEmbed, { toEmbedUrl } from "@/web/components/VideoEmbed";
import { cn } from "@/shared/lib/utils";
import { BrandMark } from "@/shared/components/ui/brand-mark";
import { fastImage, HERO_SIDE, THUMB_SIDE } from "@/shared/lib/fastImage";
import { loopUrl } from "@/shared/lib/exerciseLoop";
import { animationThumb, isAnimatedImage } from "@/shared/lib/exerciseDrive";
import { MuscleMap } from "@/app/components/MuscleMap";
import ExerciseLoop, { useLoopsAllowed } from "@/app/components/ExerciseLoop";
import { exerciseFigure } from "@/shared/lib/exerciseFigure";
import { isGymVisual } from "@/shared/lib/gymVisual";
import { isArtwork } from "@/shared/lib/exerciseArtwork";
import { isFigure } from "@/shared/lib/bundledFigure";
import { pickExerciseImage, useExerciseImage, useLightMedia } from "@/shared/lib/exerciseLightMedia";
import { useTheme } from "next-themes";

export const isDirectFile = (url: string) => /\.(mp4|webm|mov|m4v)(\?|$)/i.test(url);

type MotionProps = {
  pattern?: string | null;
  stimulus?: string | null;
  load?: string | null;
  muscleGroup?: string | null;
};

const musclesOf = (muscleGroup: string | null | undefined) => (muscleGroup?.trim() ? [muscleGroup.trim()] : []);

const THUMB_SIZES = {
  xs: "h-8 w-8",
  sm: "h-10 w-10",
  md: "h-12 w-12",
  lg: "h-16 w-16",
  xl: "h-[84px] w-[84px]",
} as const;

const SILHOUETTE = { xs: 15, sm: 19, md: 23, lg: 31, xl: 40, video: 30 } as const;

export type ExerciseThumbSize = keyof typeof THUMB_SIZES;

type ThumbProps = MotionProps & {
  image?: string | null;
  video?: string | null;
  name?: string | null;
  size?: ExerciseThumbSize;
  aspect?: "square" | "video";
  completed?: boolean;
  className?: string;
  /** Admin: enseña la foto y el clip propios del ejercicio, no la figura 3D. */
  own?: boolean;
  /** En círculo (como en el entreno y el iPhone): un ejercicio siempre se ve redondo y la figura, entera. */
  circular?: boolean;
};

/**
 * Miniatura de ejercicio. El MuscleMap es siempre visible como base — nunca
 * hay hueco. La foto aparece encima con fade-in cuando llega, tanto si viene
 * de caché (instantáneo) como de red (suave, 200ms). Sin foto: el músculo solo.
 */
export const ExerciseThumb = memo(function ExerciseThumb({
  image: libraryImage,
  video: ownVideo,
  name,
  pattern,
  muscleGroup,
  size = "md",
  aspect = "square",
  completed = false,
  className = "",
  own = false,
  circular = false,
}: ThumbProps) {
  // La miniatura del ejercicio para la apariencia actual (`exercise_media`, «modo-claro»/«modo-oscuro»).
  const lightImage = useExerciseImage(own ? null : name, libraryImage);
  const ownImage = own ? libraryImage : lightImage;
  // Foto de su apariencia: el hueco del color de su fondo (blanco en claro, negro en oscuro) y se funde.
  const { resolvedTheme } = useTheme();
  // GymVisual tiene fondo blanco propio; en modo oscuro el contenedor también va en blanco para que case.
  const themedTile = isFigure(ownImage) ? null : !own && lightImage !== libraryImage ? (resolvedTheme === "light" ? "bg-white" : "bg-black") : isGymVisual(ownImage) ? "bg-white" : null;
  // La imagen del ejercicio manda (la que se administra en Admin → Ejercicios: `exercise_media` o
  // `image_url`); la figura 3D propia solo rellena el hueco de un ejercicio que no tiene ninguna.
  const figure = own || ownImage ? null : exerciseFigure({ name, pattern, muscleGroup });
  const image = figure?.image ?? ownImage;
  const video = figure ? null : ownVideo;
  const box = aspect === "video" ? "aspect-video w-28" : THUMB_SIZES[size];
  const [broken, setBroken] = useState<string | null>(null);
  // loaded: true en cuanto el navegador ha decodificado la imagen (onLoad).
  const [loaded, setLoaded] = useState(false);
  // Listas: la animación pequeña (`-thumb.apng`); si falla, la grande; si falla también, la silueta.
  const small = figure ? null : animationThumb(image);
  const source = small && broken !== small ? small : image && broken !== image ? image : null;
  const photo = source ? fastImage(source, THUMB_SIDE) : null;
  const artwork = !figure && (isArtwork(image) || ownImage !== libraryImage);

  return (
    <div className={cn("relative shrink-0 overflow-hidden", circular ? "rounded-full bg-secondary" : "rounded-media", box, themedTile, className)}>
      {/* Base siempre visible: MuscleMap o fondo neutro. Nunca un hueco. */}
      {/* Con la foto ya cargada se oculta: las fotos sin fondo dejarían ver la silueta detrás. */}
      <span className={cn("absolute inset-0 flex items-center justify-center", completed && "opacity-60", photo && loaded && "opacity-0")}>
        <MuscleMap primary={musclesOf(muscleGroup)} size={SILHOUETTE[aspect === "video" ? "video" : size]} dots={false} />
      </span>

      {/* Foto encima con fade-in: opacidad 0 → 1 cuando el navegador la tiene lista */}
      {photo && (
        <img
          src={photo}
          alt={name ?? ""}
          loading="eager"
          decoding="async"
          onLoad={() => setLoaded(true)}
          onError={() => setBroken(source)}
          className={cn(
            "absolute inset-0 h-full w-full transition-opacity duration-200",
            figure ? (circular ? "object-contain p-[12%]" : "scale-[1.35] object-cover") : artwork ? cn("object-contain", circular && !isFigure(image) && "p-[12%]") : "object-cover",
            loaded ? "opacity-100" : "opacity-0",
            completed && "opacity-70",
          )}
        />
      )}

      {/* La animación sin fondo (APNG) ya se mueve: no se pone el clip encima. */}
      <ExerciseLoop src={isAnimatedImage(image) ? null : video} poster={photo} paused={completed} />

      {completed && (
        <span aria-hidden="true" className="absolute inset-0 flex items-center justify-center bg-black/50">
          <Check className="!size-5 text-primary" strokeWidth={2.75} />
        </span>
      )}
    </div>
  );
});

type Props = MotionProps & {
  video?: string | null;
  image?: string | null;
  name?: string | null;
  className?: string;
  /** Admin: la foto y el clip propios, no la figura 3D. */
  own?: boolean;
};

/**
 * Media principal ~1.25 (ratio 5:4). El MuscleMap es siempre visible — nunca fondo gris vacío.
 * La foto aparece con fade-in cuando llega, el vídeo sobre ella sin parpadeo.
 */
const ExerciseMedia = ({ video: ownVideo, image: libraryImage, name, pattern, muscleGroup, className = "", own = false }: Props) => {
  // La animación del ejercicio para la apariencia actual (`exercise_media`, «modo-claro»/«modo-oscuro»).
  const { map: themeMedia, light } = useLightMedia();
  const themedImage = own ? libraryImage : pickExerciseImage(themeMedia, name, libraryImage, light, true);
  const themed = themedImage !== libraryImage;
  const ownImage = themedImage;
  const licensed = isGymVisual(ownImage) || themed;
  // La imagen del ejercicio manda; la figura 3D propia solo rellena el hueco de uno sin imagen.
  const figure = own || ownImage ? null : exerciseFigure({ name, pattern, muscleGroup });
  const image = figure?.image ?? ownImage;
  const artwork = !figure && isArtwork(ownImage);
  const video = figure?.video ?? ownVideo;
  const loopsAllowed = useLoopsAllowed();
  const [broken, setBroken] = useState<string | null>(null);
  const [loaded, setLoaded] = useState(false);
  const [manual, setManual] = useState(false);

  const clip = isAnimatedImage(image) ? null : loopUrl(video);
  if (video && !clip && !isAnimatedImage(image) && !isDirectFile(video) && toEmbedUrl(video)) return <VideoEmbed url={video} className={className} />;

  const usable = image && broken !== image ? image : null;
  const still = usable ? fastImage(usable, HERO_SIDE) : null;

  const gymVisual = isGymVisual(ownImage);
  return (
    <div className={cn("relative aspect-[5/4] w-full overflow-hidden rounded-media", figure && "bg-black", gymVisual && "bg-white", themed && (light ? "bg-white" : "bg-black"), className)}>
      {/* Base siempre visible: MuscleMap centrado. Nunca fondo vacío. */}
      <div className={cn("absolute inset-0 flex items-center justify-center py-3", still && loaded && "opacity-0")}>
        <MuscleMap primary={musclesOf(muscleGroup)} size={84} />
      </div>

      {/* Foto con fade-in encima del MuscleMap */}
      {still && (
        <img
          src={still}
          alt={name ?? ""}
          loading="eager"
          decoding="async"
          onLoad={() => setLoaded(true)}
          onError={() => setBroken(usable)}
          className={cn(
            "absolute inset-0 h-full w-full transition-opacity duration-200",
            figure || licensed || artwork ? "object-contain" : "object-cover",
            loaded ? "opacity-100" : "opacity-0",
          )}
        />
      )}

      {clip && <ExerciseLoop src={clip} poster={still} priority force={manual} className={figure || artwork ? "[&_video]:object-contain" : undefined} />}
      {clip && !figure && !licensed && <BrandMark size={18} className="pointer-events-none absolute bottom-3 right-3 opacity-60" />}
      {clip && !loopsAllowed && (
        <button
          type="button"
          onClick={() => setManual((on) => !on)}
          aria-label={`${manual ? "Parar vídeo" : "Ver vídeo"} de técnica${name ? ` de ${name}` : ""}`}
          className="material absolute bottom-3 left-3 flex h-11 items-center gap-1.5 rounded-full pl-3.5 pr-4 type-footnote font-semibold text-foreground transition active:opacity-60"
        >
          {manual ? <Pause className="h-4 w-4 fill-current" aria-hidden="true" /> : <Play className="h-4 w-4 fill-current" aria-hidden="true" />}
          {manual ? "Parar vídeo" : "Ver vídeo"}
        </button>
      )}
    </div>
  );
};

export default ExerciseMedia;
