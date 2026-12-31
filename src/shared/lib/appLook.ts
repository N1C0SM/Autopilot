import { useEffect, useState } from "react";
import { supabase } from "@/shared/integrations/supabase/client";
import { AVATARS } from "@/shared/lib/avatarChoices";

/** Iconos que lleva dentro la app (`AppIconChoice`). Uno nuevo solo llega con una versión nueva. */
export const APP_ICONS = [
  { id: "autopilot", title: "Autopilot" }, { id: "amarillo", title: "Oliva" }, { id: "noche", title: "Noche" },
  { id: "blanco", title: "Blanco" }, { id: "sol", title: "Crema" }, { id: "sigilo", title: "Sigilo" },
  { id: "pantera", title: "Pantera" }, { id: "tortuga", title: "Tortuga" }, { id: "duo", title: "Las dos" },
] as const;

/** Admin → Iconos y fotos (`AppLook` en la app). Se guarda lo que se quita: lo nuevo sale encendido. */
export interface AppLook { icon: string; icons_off: string[]; faces_off: string[]; faces: string[] }
export const DEFAULT_LOOK: AppLook = { icon: "autopilot", icons_off: [], faces_off: [], faces: [] };

const list = (value: unknown) => (Array.isArray(value) ? [...new Set(value.filter((item): item is string => typeof item === "string"))] : []);
export function readAppLook(raw: unknown): AppLook {
  const data = (raw && typeof raw === "object" ? raw : {}) as Record<string, unknown>;
  const icon = APP_ICONS.some((item) => item.id === data.icon) ? String(data.icon) : DEFAULT_LOOK.icon;
  // El predeterminado siempre se puede elegir.
  return { icon, icons_off: list(data.icons_off).filter((id) => id !== icon), faces_off: list(data.faces_off), faces: list(data.faces).filter((url) => url.startsWith("https://")) };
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
  return !error;
}

export function useAppLook(): AppLook {
  const [look, setLook] = useState(DEFAULT_LOOK);
  useEffect(() => { let on = true; loadAppLook().then((next) => { if (on) setLook(next); }, () => undefined); return () => { on = false; }; }, []);
  return look;
}
