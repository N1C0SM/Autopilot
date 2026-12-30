import { supabase } from "@/shared/integrations/supabase/client";
import { compressImage, toBrowserFriendlyImage } from "@/shared/lib/imageCompression";
import type { ScanResultData } from "@/shared/lib/scanResultFormat";

/** El arranque con foto: el análisis se hace sin cuenta y espera en esta pestaña hasta que la creas (`PhotoStart` en la app). */
const KEY = "autopilot_photo_start";
export type PhotoStart = { photo: string; result: ScanResultData & { inferred_goal?: string; estimated?: boolean } };

export async function photoToDataUrl(input: File): Promise<string> {
  const file = await compressImage(await toBrowserFriendlyImage(input), { maxDimension: 1600, quality: 0.85 });
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(reader.result as string);
    reader.onerror = reject;
    reader.readAsDataURL(file);
  });
}

/** Un reintento y nada inventado: si la IA no ha mirado la foto, es un error y se sigue con las preguntas. */
export async function analyzePhoto(photo: string): Promise<PhotoStart["result"]> {
  const call = async () => {
    const { data, error } = await Promise.race([
      supabase.functions.invoke("analyze-physique", { body: { currentImage: photo } }),
      new Promise<never>((_, reject) => setTimeout(() => reject(new Error("timeout")), 75_000)),
    ]);
    if (error || data?.error || data?.estimated || typeof data?.physique !== "number") throw new Error("photo-start");
    return data as PhotoStart["result"];
  };
  try { return await call(); } catch { return await call(); }
}

export function savePhotoStart(start: PhotoStart) {
  try { sessionStorage.setItem(KEY, JSON.stringify(start)); } catch { /* Sin sitio, el análisis se queda solo en pantalla. */ }
}

/** Con la cuenta ya creada, la foto y su análisis pasan a «Mis escáneres». */
export async function flushPhotoStart(userId: string): Promise<void> {
  let start: PhotoStart | null = null;
  try { start = JSON.parse(sessionStorage.getItem(KEY) || "null") as PhotoStart | null; } catch { return; }
  if (!start?.photo || !start.result) return;
  const blob = await (await fetch(start.photo)).blob();
  const path = `${userId}/scan_${Date.now()}_front.jpg`;
  const { error } = await supabase.storage.from("progress-photos").upload(path, blob, { upsert: false, contentType: blob.type });
  const r = start.result as Record<string, number | null | undefined>;
  const { data, error: failed } = await supabase.from("scan_history").insert({
    user_id: userId, current_photo_url: error ? null : path, result: start.result as never,
    attractiveness: r.attractiveness, potential: r.potential, physique: r.physique, style: r.style,
  }).select("id").single();
  if (failed) return;
  sessionStorage.removeItem(KEY);
  if (!error) await supabase.from("progress_photos").insert({ user_id: userId, photo_url: path, note: "Scan · frente", taken_at: new Date().toISOString().slice(0, 10), scan_history_id: data.id });
}
