import { useEffect, useState, type CSSProperties } from "react";
import { cn } from "@/shared/lib/utils";

const POSES = import.meta.glob<string>("../../../shared/assets/mascotas/*.webp", { eager: true, query: "?url", import: "default" });

interface Props { poses: readonly string[]; /** Segundos entre gestos. */ every?: number; delay?: number; className?: string }

/** La pantera o la tortuga: sube de un salto, respira y va cambiando de gesto (quieta con «reducir movimiento»). */
export default function Mascot({ poses, every = 2.4, delay = 0, className }: Props) {
  const [pose, setPose] = useState(0);
  useEffect(() => {
    if (poses.length < 2 || window.matchMedia?.("(prefers-reduced-motion: reduce)").matches) return;
    const timer = window.setInterval(() => setPose((n) => n + 1), every * 1000);
    return () => window.clearInterval(timer);
  }, [poses, every]);
  return (
    <span aria-hidden="true" style={{ "--mascot-delay": `${delay}ms` } as CSSProperties} className={cn("mascot pointer-events-none flex select-none items-end justify-center", className)}>
      {/* Todas cargadas y una a la vista: el cambio es seco, como en un cómic, sin parpadeo. */}
      {poses.map((name, i) => {
        const on = i === pose % poses.length;
        return <img key={on ? `${name}-${pose}` : name} src={POSES[`../../../shared/assets/mascotas/${name}.webp`]} alt="" draggable={false} className={on ? `max-h-full max-w-full object-contain ${pose ? "mascot-pop" : ""}` : "hidden"} />;
      })}
    </span>
  );
}
