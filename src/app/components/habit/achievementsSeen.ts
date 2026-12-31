const seenKey = (userId: string) => `autopilot:achievements-seen:${userId}`;
/** Los nuevos desde la última vez; la primera vez no se anuncia lo que ya se tenía. */
export function takeNewAchievements(userId: string, ids: string[]): string[] {
  try {
    const raw = localStorage.getItem(seenKey(userId));
    const seen = new Set<string>(raw ? JSON.parse(raw) as string[] : []);
    localStorage.setItem(seenKey(userId), JSON.stringify([...new Set([...seen, ...ids])]));
    return raw === null ? [] : ids.filter((id) => !seen.has(id));
  } catch { return []; }
}

/** Los que ya se han celebrado al acabar el entreno no se anuncian otra vez en Progreso. */
export function markAchievementsSeen(userId: string, ids: string[]) {
  if (ids.length) takeNewAchievements(userId, ids);
}
