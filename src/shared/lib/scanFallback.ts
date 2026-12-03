/**
 * Plan C del Scan cuando el servidor no responde: la misma estimación que `estimateFromBiometrics`
 * en analyze-physique y `ScanFallback` en la app (IMC y Deurenberg), marcada como orientativa.
 */
type Bio = { height?: number | null; weight?: number | null; age?: number | null; gender?: string | null };

const round1 = (n: number) => Math.round(n * 10) / 10;

export function estimateScanFromBiometrics(b: Bio) {
  const h = Number(b.height) || 0, w = Number(b.weight) || 0, age = Number(b.age) || 30;
  const female = b.gender === "female";
  const bmi = h > 0 && w > 0 ? w / ((h / 100) ** 2) : null;
  const fat = bmi != null ? Math.max(female ? 14 : 6, Math.min(female ? 40 : 32, 1.2 * bmi + 0.23 * age - 10.8 * (female ? 0 : 1) - 5.4)) : null;
  const ideal = female ? 22 : 14;
  const physique = fat != null ? Math.max(3, Math.min(8, Math.round((8 - Math.abs(fat - ideal) / 3) * 10) / 10)) : 5;
  const lose = fat != null && fat > ideal + 4;
  return {
    physique, potential: Math.min(10, round1(physique + 2)), attractiveness: physique, style: physique, similarity: 0,
    estimated: true, confidence: 20,
    headline_diagnosis: "Estimación por tus datos: el análisis por foto no está disponible ahora mismo.",
    bottleneck: lose ? "Bajar grasa corporal para que se vea el músculo" : "Ganar masa muscular con progresión de cargas",
    summary: "No hemos podido leer tus fotos en este momento, así que te damos una estimación orientativa con tu altura, peso y edad. Repite el scan más tarde para la lectura completa por foto.",
    improvements: lose
      ? [{ label: "Déficit moderado de 300-500 kcal", priority: "Alta" }, { label: "Fuerza 3-4 días por semana", priority: "Alta" }, { label: "Proteína alta en cada comida", priority: "Media" }]
      : [{ label: "Superávit ligero de 200-300 kcal", priority: "Alta" }, { label: "Sube cargas cada semana", priority: "Alta" }, { label: "Duerme 7-9 horas", priority: "Media" }],
  };
}

/** Lo que el usuario sí puede resolver: demasiados análisis seguidos o sin conexión. */
export function isScanHardStop(e: unknown): boolean {
  const err = e as { name?: string; message?: string; context?: { status?: number } } | null;
  const msg = String(err?.message ?? "").toLowerCase();
  return err?.context?.status === 429 || msg.includes("too many") || err?.name === "FunctionsFetchError"
    || (typeof navigator !== "undefined" && navigator.onLine === false);
}
