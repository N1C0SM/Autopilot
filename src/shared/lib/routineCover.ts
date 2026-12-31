import { supabase } from "@/shared/integrations/supabase/client";
import { compressImage, toBrowserFriendlyImage } from "@/shared/lib/imageCompression";

/** Foto propia de una rutina o de un grupo: a la carpeta del usuario en `avatars`, como `RoutineCoverUpload` en la app. */
export async function uploadRoutineCover(userId: string, file: File, kind: "routine" | "group" = "routine"): Promise<string | null> {
  try {
    const image = await compressImage(await toBrowserFriendlyImage(file), { maxDimension: kind === "group" ? 800 : 1600, quality: 0.8 });
    const path = `${userId}/${kind}-${crypto.randomUUID()}.${/^image\/(png|webp|gif)$/.exec(image.type)?.[1] ?? "jpg"}`;
    const { error } = await supabase.storage.from("avatars").upload(path, image, { contentType: image.type || "image/jpeg" });
    return error ? null : supabase.storage.from("avatars").getPublicUrl(path).data.publicUrl;
  } catch {
    return null;
  }
}
