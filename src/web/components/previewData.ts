import { buildExerciseHistory } from "@/shared/lib/workoutMetrics";

// Isolated illustrative data: never a customer's plan or recorded results.
export const previewExercises = [
  { name: "Press banca", sets: 3, reps: 9, load: "20 kg", last: "18 kg × 10", image: "/figuras/poster/press-banca.webp" },
  { name: "Remo en máquina", sets: 3, reps: 11, load: "16 kg", last: "14 kg × 12", image: "/figuras/poster/remo-maquina.webp" },
  { name: "Prensa", sets: 3, reps: 9, load: "14 kg", last: "14 kg × 8", image: "/figuras/poster/prensa.webp" },
];

export const previewHistory = buildExerciseHistory([
  ["2026-09-04", "18", 10], ["2026-09-11", "18", 11],
  ["2026-09-18", "20", 9], ["2026-09-25", "20", 10],
].map(([logged_at, weight, reps]) => ({
  exercise_name: "Press banca", logged_at: String(logged_at),
  sets_completed: Array.from({ length: 3 }, () => ({ weight, reps, done: true })),
}))) ["Press banca"];