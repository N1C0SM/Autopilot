import { ACHIEVEMENTS, type HabitAchievement } from "@/shared/lib/habit";

/** Lo que se lleva cada logro: un icono (solo en el iPhone), una foto de perfil, un sonido de descanso o una tarjeta (`Reward` en la app). */
export type RewardKind = "icon" | "face" | "sound" | "card";
export interface Reward { achievement: string; kind: RewardKind; id: string; title: string }
export const ACHIEVEMENT_REWARDS: Reward[] = [
  { achievement: "s1", kind: "face", id: "rugido", title: "Rugido" },
  { achievement: "s10", kind: "icon", id: "noche", title: "Noche" },
  { achievement: "s25", kind: "sound", id: "boxeo", title: "Campana de boxeo" },
  { achievement: "s50", kind: "card", id: "historia", title: "Mi historia" },
  { achievement: "s100", kind: "icon", id: "duo", title: "Las dos" },
  { achievement: "v10", kind: "icon", id: "sol", title: "Crema" },
  { achievement: "v50", kind: "face", id: "salto", title: "Salto" },
  { achievement: "v100", kind: "sound", id: "ballena", title: "Ballena" },
  { achievement: "v420", kind: "icon", id: "espacio", title: "Espacio" },
  { achievement: "r4", kind: "icon", id: "amarillo", title: "Oliva" },
  { achievement: "r12", kind: "icon", id: "pantera", title: "Pantera" },
  { achievement: "r26", kind: "icon", id: "fuego", title: "Fuego" },
  { achievement: "r52", kind: "icon", id: "anual", title: "Un año" },
  { achievement: "l2", kind: "face", id: "press", title: "Press" },
  { achievement: "l4", kind: "icon", id: "diamante", title: "Diamante" },
  { achievement: "f_lunes", kind: "sound", id: "despertador", title: "Despertador" },
  { achievement: "f_finde", kind: "icon", id: "blanco", title: "Blanco" },
  { achievement: "f_vuelta", kind: "icon", id: "tortuga", title: "Tortuga" },
  { achievement: "f_bestia", kind: "icon", id: "sigilo", title: "Sigilo" },
  { achievement: "f_explora", kind: "face", id: "selfie", title: "Selfi" },
  { achievement: "f_uvas", kind: "sound", id: "campanadas", title: "Campanadas" },
];
const WHAT: Record<RewardKind, string> = { icon: "el icono", face: "la foto de perfil", sound: "el sonido de descanso", card: "la tarjeta" };
export const rewardOf = (achievement: string) => ACHIEVEMENT_REWARDS.find((r) => r.achievement === achievement);
/** «Te da el icono «Noche»». */
export const rewardLine = (r: Reward, done: boolean) => `${done ? "Tienes" : "Te da"} ${WHAT[r.kind]} «${r.title}»`;
/** Dónde se usa. */
export const rewardPlace = (r: Reward) => ({
  icon: "Un icono para la app. Póntelo en el iPhone, en Ajustes, Apariencia.", face: "Una foto para tu perfil. Póntela en Ajustes, tocando tu nombre.",
  sound: "Un sonido para el final del descanso. Elígelo en Ajustes, Tu forma de entrenar.", card: "Todo lo que llevas, en una tarjeta para compartir. Está en Progreso, Logros.",
})[r.kind];
/** Con qué logro se gana algo; `undefined` si es de todos. */
export function goalFor(kind: RewardKind, id: string): HabitAchievement | undefined {
  const reward = ACHIEVEMENT_REWARDS.find((r) => r.kind === kind && r.id === id);
  return reward && ACHIEVEMENTS.find((a) => a.id === reward.achievement);
}
export const goalLine = (goal: HabitAchievement) => `Se gana con «${goal.title}»: ${goal.detail.charAt(0).toLowerCase()}${goal.detail.slice(1)}.`;

const key = (userId: string) => `autopilot:achievements-owned:${userId}`;
/** Los logros que ya tienes, para saber qué se te abre. Una vez ganado, se queda. */
export function ownedAchievements(userId: string): Set<string> {
  try { return new Set(JSON.parse(localStorage.getItem(key(userId)) ?? "[]") as string[]); } catch { return new Set(); }
}
export function saveOwnedAchievements(userId: string, ids: string[]) {
  try { localStorage.setItem(key(userId), JSON.stringify([...new Set([...ownedAchievements(userId), ...ids])])); } catch { /* sin almacenamiento */ }
}
