// Una cuenta admin también entrena: se queda en el modo que eligió la última vez (en la app, `SessionModel.setTraining`).
const key = (userId: string) => `autopilot:admin-trains:${userId.toLowerCase()}`;

export const adminTrains = (userId: string): boolean => {
  try { return localStorage.getItem(key(userId)) === "1"; } catch { return false; }
};

export const setAdminTrains = (userId: string, on: boolean): void => {
  try { localStorage.setItem(key(userId), on ? "1" : "0"); } catch { /* sin almacenamiento: vale para esta visita */ }
};

/** A dónde entra una cuenta admin: a su panel o a entrenar. */
export const adminEntry = (userId: string): string => (adminTrains(userId) ? `/dashboard/user/${userId}` : "/admin");
