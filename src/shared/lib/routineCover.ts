import { supabase } from "@/shared/integrations/supabase/client";
import { compressImage, toBrowserFriendlyImage } from "@/shared/lib/imageCompression";

/** Foto propia de una rutina: a la carpeta del usuario en `avatars`, como `RoutineCoverUpload` en la app. */
export async function uploadRoutineCover(userId: string, file: File): Promise<string | null> {
  try {
    const image = await compressImage(await toBrowserFriendlyImage(file), { maxDimension: 1600, quality: 0.8 });
    const path = `${userId}/routine-${crypto.randomUUID()}.${/^image\/(png|webp|gif)$/.exec(image.type)?.[1] ?? "jpg"}`;
    const { error } = await supabase.storage.from("avatars").upload(path, image, { contentType: image.type || "image/jpeg" });
    return error ? null : supabase.storage.from("avatars").getPublicUrl(path).data.publicUrl;
  } catch {
    return null;
  }
}
