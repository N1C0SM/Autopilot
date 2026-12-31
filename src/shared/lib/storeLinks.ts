import { useEffect, useState } from "react";
import { supabase } from "@/shared/integrations/supabase/client";
import { isIOSNative } from "@/shared/lib/platform";

/** Los enlaces de Admin → Página web → «Botones de App Store y Google Play». Vacío: ese botón no sale. */
export interface StoreLinks { ios: string; android: string }
type Row = { show_app_download?: boolean | null; app_store_url?: string | null; play_store_url?: string | null };

const NONE: StoreLinks = { ios: "", android: "" };
const KEY = "store-links";
const web = (url?: string | null) => (/^https:\/\/\S+$/i.test((url ?? "").trim()) ? (url ?? "").trim() : "");

/** Con el interruptor apagado o sin enlace no hay botón: nunca se enlaza a otra parte. */
export const storeLinks = (row?: Row | null): StoreLinks =>
  !row || row.show_app_download === false ? NONE : { ios: web(row.app_store_url), android: web(row.play_store_url) };

/** El número de la app en la App Store, para el aviso propio de Safari. */
export const appStoreId = (url: string) => url.match(/\/id(\d{6,})/)?.[1] ?? null;

/** En un iPhone solo su tienda; en un Android, la suya; en un ordenador, las dos. */
export const linksForDevice = (links: StoreLinks, agent: string): StoreLinks =>
  /iPhone|iPad|iPod/i.test(agent) ? { ...links, android: "" } : /Android/i.test(agent) ? { ...links, ios: "" } : links;

const saved = (): StoreLinks => {
  try { return { ...NONE, ...JSON.parse(localStorage.getItem(KEY) ?? "{}") }; } catch { return NONE; }
};

/** Lo último visto sale en el primer fotograma, sin saltos; dentro de la app del iPhone no hay nada que descargar. */
export function useStoreLinks(): StoreLinks {
  const inside = isIOSNative();
  const [links, setLinks] = useState<StoreLinks>(() => (inside ? NONE : saved()));
  useEffect(() => {
    if (inside) return;
    let alive = true;
    void Promise.resolve(supabase.rpc("get_public_settings")).then(({ data, error }) => {
      if (!alive || error) return;
      const next = storeLinks((Array.isArray(data) ? data[0] : data) as Row | null);
      setLinks(next);
      try { localStorage.setItem(KEY, JSON.stringify(next)); } catch { /* sin guardar, sale un poco más tarde */ }
    }, () => undefined);
    return () => { alive = false; };
  }, [inside]);
  return linksForDevice(links, typeof navigator === "undefined" ? "" : navigator.userAgent);
}
