const GYM_EQUIPMENT_RE = /polea|cable|mancuerna|dumbbell|kettlebell|pesa rusa|goblet|barra ol[ií]mpica|press banca|m[aá]quina|prensa|smith|multipower|landmine|lastr|disco|barra t\b|trap bar|glute-ham|ghr|farmer/i;

interface ExerciseCandidate {
  name?: string | null;
  exercise_type?: string | null;
  level?: number | null;
}

export function isBodyweightOk(exercise: ExerciseCandidate): boolean {
  if (exercise.exercise_type === "Gimnasio") return false;
  return !GYM_EQUIPMENT_RE.test(exercise.name || "");
}

/**
 * Respaldo para sesiones cuyos músculos no tienen ejercicios aprobados asignados.
 * Conserva el filtro de material y nivel: nunca mezcla máquinas en calistenia.
 */
export function fallbackExerciseCandidates<T extends ExerciseCandidate>(
  exerciseLib: Record<string, T[]>,
  exerciseType: string,
  userLevel: number,
): T[] {
  return Object.values(exerciseLib).flat().filter((exercise) => {
    if (exerciseType === "Gimnasio" && exercise.exercise_type === "Calistenia") return false;
    if (exerciseType === "Calistenia" && !isBodyweightOk(exercise)) return false;
    return (exercise.level ?? 1) <= userLevel + 1;
  });
}
