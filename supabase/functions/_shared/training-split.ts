export interface RoutineDay {
  name: string;
  muscles: string[];
}

interface SkillSplitProfile {
  priorityMuscles: readonly string[];
}

const FULL_BODY: RoutineDay[] = [
  { name: "Full Body A", muscles: ["Pecho", "Espalda", "Piernas", "Hombros", "Core"] },
  { name: "Full Body B", muscles: ["Pecho", "Espalda", "Glúteos", "Isquiotibiales", "Bíceps", "Core"] },
  { name: "Full Body C", muscles: ["Pecho", "Espalda", "Piernas", "Hombros", "Tríceps", "Core"] },
];

const TORSO_PIERNA: RoutineDay[] = [
  { name: "Torso A", muscles: ["Pecho", "Espalda", "Hombros", "Romboides", "Tríceps"] },
  { name: "Pierna A", muscles: ["Piernas", "Glúteos", "Isquiotibiales", "Gemelos", "Core"] },
  { name: "Torso B", muscles: ["Pecho", "Espalda", "Bíceps", "Trapecios"] },
  { name: "Pierna B", muscles: ["Piernas", "Glúteos", "Isquiotibiales", "Aductores", "Abductores", "Core"] },
];

const PUSH_PULL_LEGS: RoutineDay[] = [
  { name: "Push A", muscles: ["Pecho", "Hombros", "Tríceps"] },
  { name: "Pull A", muscles: ["Espalda", "Bíceps", "Romboides", "Trapecios"] },
  { name: "Legs A", muscles: ["Piernas", "Glúteos", "Isquiotibiales", "Gemelos", "Core"] },
  { name: "Push B", muscles: ["Pecho", "Hombros", "Tríceps"] },
  { name: "Pull B", muscles: ["Espalda", "Bíceps", "Lumbares", "Antebrazos"] },
  { name: "Legs B", muscles: ["Piernas", "Glúteos", "Isquiotibiales", "Aductores", "Abductores", "Core"] },
];

function repeatSplit(split: readonly RoutineDay[], count: number): RoutineDay[] {
  return Array.from({ length: count }, (_, index) => {
    const source = split[index % split.length];
    const cycle = Math.floor(index / split.length);
    return {
      name: cycle === 0 ? source.name : `${source.name} · ${cycle + 1}`,
      muscles: [...source.muscles],
    };
  });
}

function coachSplit(days: number): RoutineDay[] {
  if (days >= 6) return PUSH_PULL_LEGS.map((day) => ({ ...day, muscles: [...day.muscles] }));
  if (days >= 4) return [
    { name: "Upper A", muscles: ["Pecho", "Espalda", "Hombros", "Romboides"] },
    { name: "Lower A", muscles: ["Piernas", "Glúteos", "Isquiotibiales", "Gemelos", "Core"] },
    { name: "Upper B", muscles: ["Pecho", "Espalda", "Bíceps", "Tríceps", "Trapecios"] },
    { name: "Lower B", muscles: ["Piernas", "Glúteos", "Isquiotibiales", "Aductores", "Abductores", "Core"] },
  ];
  if (days >= 3) return [
    { name: "Full Body A", muscles: ["Pecho", "Espalda", "Piernas", "Gemelos"] },
    { name: "Full Body B", muscles: ["Hombros", "Piernas", "Core"] },
    { name: "Full Body C", muscles: ["Espalda", "Pecho", "Glúteos", "Isquiotibiales"] },
  ];
  return [
    { name: "Full Body A", muscles: ["Pecho", "Espalda", "Piernas", "Core"] },
    { name: "Full Body B", muscles: ["Hombros", "Piernas", "Glúteos", "Isquiotibiales", "Core"] },
  ];
}

/** Reparte las sesiones respetando la estructura guardada en el onboarding. */
export function getGymSplit(
  daysAvailable: number,
  skillProfile: SkillSplitProfile | null,
  requestedStructure = "coach",
): RoutineDay[] {
  const days = Number.isFinite(daysAvailable)
    ? Math.min(Math.max(Math.floor(daysAvailable), 1), 6)
    : 4;

  let baseSplit: RoutineDay[];
  switch (requestedStructure) {
    case "full_body":
      baseSplit = repeatSplit(FULL_BODY, days);
      break;
    case "torso_pierna":
      baseSplit = repeatSplit(TORSO_PIERNA, days);
      break;
    case "ppl":
      // Con dos días, ambos incluyen pierna para no dejar un grupo grande fuera de la semana.
      baseSplit = days === 2
        ? [
          { name: "PPL · Empuje y pierna", muscles: ["Pecho", "Hombros", "Tríceps", "Piernas", "Glúteos", "Core"] },
          { name: "PPL · Tirón y pierna", muscles: ["Espalda", "Bíceps", "Piernas", "Isquiotibiales", "Gemelos", "Core"] },
        ]
        : repeatSplit(PUSH_PULL_LEGS, days);
      break;
    default:
      baseSplit = coachSplit(days);
  }

  // Mantiene los músculos prioritarios detectados por el perfil/scan en los días relacionados.
  if (skillProfile) {
    for (const day of baseSplit) {
      for (const muscle of skillProfile.priorityMuscles) {
        if (day.muscles.includes(muscle)) continue;
        const hasRelated = day.muscles.some((dayMuscle) =>
          (dayMuscle === "Pecho" && muscle === "Tríceps")
          || (dayMuscle === "Espalda" && muscle === "Bíceps")
          || (dayMuscle === "Hombros" && (muscle === "Core" || muscle === "Tríceps"))
          || (dayMuscle === "Piernas" && (muscle === "Glúteos" || muscle === "Core")),
        );
        if (hasRelated) day.muscles.push(muscle);
      }
    }
  }

  return baseSplit;
}
