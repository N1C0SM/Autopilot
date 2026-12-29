import type { CSSProperties } from "react";

/** Estallido de un golpe (`ComicBurst` en la app): una onda y chispas doradas que salen disparadas. Una sola vez. */
export default function ComicBurst({ className = "" }: { className?: string }) {
  return (
    <span aria-hidden className={`comic-burst pointer-events-none absolute left-1/2 ${className}`}>
      <i />
      {Array.from({ length: 18 }, (_, i) => <b key={i} style={{ "--a": `${i * 20}deg`, "--r": i % 2 ? "250px" : "330px" } as CSSProperties} className={i % 3 ? "bg-primary" : "bg-white"} />)}
    </span>
  );
}
