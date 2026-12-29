import { CalendarDays, Clock3, Target } from "lucide-react";
import { readConfiguratorDraft } from "@/shared/lib/configuratorDraft";

const GOAL: Record<string, string> = { lose_weight: "Perder grasa", gain_muscle: "Ganar músculo", recomp: "Recomposición", general_health: "Fuerza y salud" };

/** Lo que se guarda al crear la cuenta: tu objetivo, tus días y tu tiempo, en una tarjeta. */
export default function QuizPlanCard() {
  const plan = readConfiguratorDraft<{ goal?: string; days?: number[]; minutes?: number }>()?.data;
  if (!plan?.goal || !plan.days?.length) return null;
  const figures = [
    { icon: Target, value: GOAL[plan.goal] ?? "Tu objetivo", label: "Objetivo" },
    { icon: CalendarDays, value: `${plan.days.length} días`, label: "Cada semana" },
    { icon: Clock3, value: `${plan.minutes ?? 55} min`, label: "Por sesión" },
  ];
  return (
    <ul aria-label="Tu plan" className="grid grid-cols-3 rounded-card bg-card py-4">
      {figures.map(({ icon: Icon, value, label }) => (
        <li key={label} className="flex flex-col items-center gap-1 px-1 text-center">
          <Icon className="h-5 w-5 text-primary" strokeWidth={2.25} aria-hidden="true" />
          <span className="type-subhead font-bold">{value}</span>
          <span className="type-footnote text-muted-foreground">{label}</span>
        </li>
      ))}
    </ul>
  );
}
