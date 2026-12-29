import { useState, type CSSProperties } from "react";
import { hapticTap } from "@/shared/lib/native";
import { cn } from "@/shared/lib/utils";
import { RIG } from "@/shared/lib/pantherRig";
import LivePanther from "@/app/components/dashboard/LivePanther";

const POSES = import.meta.glob<string>("../../../shared/assets/mascotas/*.webp", { eager: true, query: "?url", import: "default" });
const START = { left: ["-190px", "35%", "-35deg", "0.6"], right: ["190px", "35%", "35deg", "0.6"], drop: ["0px", "-60px", "-14deg", "1.9"] };

/** Un gesto de la pantera o la tortuga: salta desde su lado (o cae de golpe), se balancea y da un salto si la tocas. Cambia solo con lo que haces. */
export default function Mascot({ name, delay = 0, from = "drop", talking = false, className }: { name: string; delay?: number; from?: keyof typeof START; talking?: boolean; className?: string }) {
  const [x, y, turn, scale] = START[from];
  const [hop, setHop] = useState(false);
  // La pantera va viva (habla, parpadea, mueve cabeza, mano y cola); con «reducir movimiento» o sin WebGL, la imagen.
  const rig = RIG[name.replace("pantera-", "")];
  const [still, setStill] = useState(() => !rig || typeof WebGLRenderingContext === "undefined" || !!window.matchMedia?.("(prefers-reduced-motion: reduce)").matches);
  const src = POSES[`../../../shared/assets/mascotas/${name}.webp`];
  return (
    <span aria-hidden="true" style={{ "--mascot-delay": `${delay}ms`, "--mx": x, "--my": y, "--mr": turn, "--ms": scale } as CSSProperties} className={cn("mascot flex select-none items-end justify-center", className)}>
      <span onClick={() => { void hapticTap(); setHop(true); }} onAnimationEnd={(e) => { if (e.animationName === "mascot-hop") setHop(false); }} className={cn("mascot-body flex h-full w-full items-end justify-center", hop && "hop")}>
        {rig && !still ? <LivePanther key={name} src={src} rig={rig} talking={talking} onFail={() => setStill(true)} /> : <img src={src} alt="" draggable={false} className="max-h-full max-w-full object-contain" />}
      </span>
    </span>
  );
}
