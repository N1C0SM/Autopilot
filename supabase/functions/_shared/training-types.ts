export type ExerciseTrackingMode = 'weighted_reps' | 'bodyweight_reps' | 'weighted_bodyweight' | 'seconds_only' | 'assisted_reps';

/** Una bajada del dropset: se hace justo después del segmento anterior, sin descansar. */
export interface WorkoutSetDrop {
  reps: number;
  weight: string;
}

export interface GymExerciseEntry {
  exercise_id: string;
  tracking_mode?: ExerciseTrackingMode | null;
  name: string;
  series: number;
  reps: number;
  weight: string;
  rest: string;
  image_url?: string | null;
  video_url?: string | null;
  muscle_group?: string | null;
  exercise_type?: string | null;
  fatigue_level?: string | null;
  /** Superserie con el siguiente ejercicio de la sesión: se hacen seguidos, sin descanso entre ellos. */
  superset?: boolean | null;
  /** Tipo de cada serie de la rutina, en orden (las que falten son normales). */
  set_kinds?: ("warmup" | "normal" | "failure" | "drop")[] | null;
  /** Bajadas del dropset por serie: set_drops[i] son las bajadas de la serie i (null si la serie no es dropset). */
  set_drops?: (WorkoutSetDrop[] | null)[] | null;
  /** Kilos y repeticiones de cada serie, solo si no son iguales en todas (si no, valen `weight` y `reps`). */
  set_targets?: { weight: string; reps: string }[] | null;
}

export interface DayPlan {
  day: string;
  type: "actividad" | "gimnasio";
  // actividad
  sport?: string;
  intensity?: string;
  duration?: string;
  // gimnasio
  routine_name?: string;
  day_title?: string;
  muscle_focus?: string;
  exercises?: GymExerciseEntry[];
  /** Día creado o editado a mano: el piloto automático no lo sustituye sin permiso. */
  custom?: boolean;
  /** Identificador de la rutina padre: varios días comparten el mismo `routine_id` para formar una rutina de varios días. */
  routine_id?: string;
  /** Emoji que el usuario eligió para la sesión (si no hay, se ve su foto). */
  session_icon?: string;
  cover_url?: string;
}
