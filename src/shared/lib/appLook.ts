import { useEffect, useState } from "react";
import { supabase } from "@/shared/integrations/supabase/client";
import { AVATARS } from "@/shared/lib/avatarChoices";

/** Iconos que lleva dentro la app (`AppIconChoice`). Uno nuevo solo llega con una versión nueva. */
export const APP_ICONS = [
  { id: "autopilot", title: "Autopilot" }, { id: "amarillo", title: "Oliva" }, { id: "noche", title: "Noche" },
  { id: "blanco", title: "Blanco" }, { id: "sol", title: "Crema" }, { id: "sigilo", title: "Sigilo" },
  { id: "pantera", title: "Pantera" }, { id: "tortuga", title: "Tortuga" }, { id: "duo", title: "Las dos" },
  { id: "fuego", title: "Fuego" }, { id: "anual", title: "Un año" }, { id: "espacio", title: "Espacio" }, { id: "diamante", title: "Diamante" },
] as const;

/** Un icono subido por el admin. iOS solo deja usar los que van dentro de la app: `scripts/pull-icons.mjs` los mete antes de compilar. */
export interface ExtraIcon { id: string; title: string; url: string }
/** Admin → Iconos y fotos (`AppLook` en la app). Se guarda lo que se quita: lo nuevo sale encendido. */
export interface AppLook { icon: string; icons_off: string[]; icons: ExtraIcon[]; faces_off: string[]; faces: string[] }
export const DEFAULT_LOOK: AppLook = { icon: "autopilot", icons_off: [], icons: [], faces_off: [], faces: [] };

const list = (value: unknown) => (Array.isArray(value) ? [...new Set(value.filter((item): item is string => typeof item === "string"))] : []);
export function readAppLook(raw: unknown): AppLook {
  const data = (raw && typeof raw === "object" ? raw : {}) as Record<string, unknown>;
  const icons = (Array.isArray(data.icons) ? data.icons as Partial<ExtraIcon>[] : [])
    .filter((item) => /^x[0-9a-f]{8}$/.test(String(item?.id)) && String(item?.url).startsWith("https://"))
    .map((item) => ({ id: String(item.id), title: String(item.title ?? ""), url: String(item.url) }));
  const icon = [...APP_ICONS, ...icons].some((item) => item.id === data.icon) ? String(data.icon) : DEFAULT_LOOK.icon;
  // El predeterminado siempre se puede elegir.
  return { icon, icons_off: list(data.icons_off).filter((id) => id !== icon), icons, faces_off: list(data.faces_off), faces: list(data.faces).filter((url) => url.startsWith("https://")) };
}
export const lookFaces = (look: AppLook) => AVATARS.filter((item) => !look.faces_off.includes(item.id));

const table = () => (supabase as unknown as { from: (name: string) => ReturnType<typeof supabase.from> }).from("app_look");

/** Sin la tabla o sin red, todo como viene de casa. */
export async function loadAppLook(): Promise<AppLook> {
  const { data } = await table().select("config").limit(1).maybeSingle();
  return readAppLook((data as { config?: unknown } | null)?.config);
}
export async function saveAppLook(look: AppLook): Promise<boolean> {
  const { error } = await table().upsert({ id: true, config: look, updated_at: new Date().toISOString() } as never);
  // La lista pública que lee `scripts/pull-icons.mjs` al preparar una versión.
  if (!error) void supabase.storage.from("site-assets").upload("app-icons/index.json", new Blob([JSON.stringify(look.icons)], { type: "application/json" }), { upsert: true, contentType: "application/json", cacheControl: "0" });
  return !error;
}

/** Cuadrado de 1024 sin transparencia, como lo pide Apple. */
export async function squareIcon(file: File): Promise<Blob> {
  const image = await createImageBitmap(file), side = Math.min(image.width, image.height);
  const canvas = document.createElement("canvas");
  canvas.width = canvas.height = 1024;
  const ctx = canvas.getContext("2d")!;
  ctx.fillStyle = "#0B0A08"; ctx.fillRect(0, 0, 1024, 1024);
  ctx.imageSmoothingQuality = "high";
  ctx.drawImage(image, (image.width - side) / 2, (image.height - side) / 2, side, side, 0, 0, 1024, 1024);
  return new Promise((resolve, reject) => canvas.toBlob((blob) => (blob ? resolve(blob) : reject(new Error("png"))), "image/png"));
}

export function useAppLook(): AppLook {
  const [look, setLook] = useState(DEFAULT_LOOK);
  useEffect(() => { let on = true; loadAppLook().then((next) => { if (on) setLook(next); }, () => undefined); return () => { on = false; }; }, []);
  return look;
}
