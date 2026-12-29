import { useState, type CSSProperties } from "react";
import { hapticTap } from "@/shared/lib/native";
import { cn } from "@/shared/lib/utils";

const POSES = import.meta.glob<string>("../../../shared/assets/mascotas/*.webp", { eager: true, query: "?url", import: "default" });
const START = { left: ["-190px", "35%", "-35deg", "0.6"], right: ["190px", "35%", "35deg", "0.6"], drop: ["0px", "-60px", "-14deg", "1.9"] };

/** Un gesto de la pantera o la tortuga: salta desde su lado (o cae de golpe), se balancea y da un salto si la tocas. Cambia solo con lo que haces. */
export default function Mascot({ name, delay = 0, from = "drop", className }: { name: string; delay?: number; from?: keyof typeof START; className?: string }) {
  const [x, y, turn, scale] = START[from];
  const [hop, setHop] = useState(false);
  return (
    <span aria-hidden="true" style={{ "--mascot-delay": `${delay}ms`, "--mx": x, "--my": y, "--mr": turn, "--ms": scale } as CSSProperties} className={cn("mascot flex select-none items-end justify-center", className)}>
      <img src={POSES[`../../../shared/assets/mascotas/${name}.webp`]} alt="" draggable={false} onClick={() => { void hapticTap(); setHop(true); }} onAnimationEnd={(e) => { if (e.animationName === "mascot-hop") setHop(false); }} className={cn(hop && "hop", "max-h-full max-w-full object-contain")} />
    </span>
  );
}
