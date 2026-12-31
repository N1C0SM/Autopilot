import type { ComponentType } from "react";
import { BarChart3, Users, PersonStanding, TrendingUp } from "lucide-react";
import { NutritionIcon } from "@/app/components/mobile/tabIcons";

/** Lo que Plus incluye de verdad (los mismos textos que `PlusWelcome.perks` en la app). */
const PERKS: { icon: ComponentType<{ className?: string; strokeWidth?: number | string }>; title: string; detail: string }[] = [
  { icon: NutritionIcon, title: "Nutrición", detail: "Tus comidas de cada día, solo con lo que te gusta" },
  { icon: PersonStanding, title: "Escáner completo", detail: "Tu físico a fondo y un plan listo para aplicar" },
  { icon: TrendingUp, title: "Progresión de cargas", detail: "Cuánto peso subir, según tus registros" },
  { icon: BarChart3, title: "Estadísticas avanzadas", detail: "Tu evolución, con más detalle" },
  { icon: Users, title: "Ranking con amigos", detail: "Quién entrena más y quién gana en cada músculo" },
];

export default function PlusPerkList({ delay = 0 }: { delay?: number }) {
  return (
    <ul className="surface-card w-full px-4 py-1.5 text-left">
      {PERKS.map(({ icon: Icon, title, detail }, i) => (
        <li key={title} className="reveal-up flex items-center gap-3 py-2.5" style={{ animationDelay: `${delay + i * 170}ms` }}>
          <span aria-hidden className="flex w-8 shrink-0 items-center justify-center"><Icon className="h-6 w-6" strokeWidth={1.6} /></span>
          <span className="min-w-0">
            <span className="block type-headline">{title}</span>
            <span className="block type-subhead text-muted-foreground">{detail}</span>
          </span>
        </li>
      ))}
    </ul>
  );
}
