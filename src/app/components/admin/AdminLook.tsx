import { useEffect, useRef, useState, type ReactNode } from "react";
import { Check, ImagePlus, X } from "lucide-react";
import { toast } from "sonner";
import { supabase } from "@/shared/integrations/supabase/client";
import { AppIconMark, ICON_THEMES } from "@/shared/components/ui/app-icon-mark";
import { Spinner } from "@/shared/components/ui/spinner";
import { APP_ICONS, loadAppLook, saveAppLook, squareIcon, type AppLook } from "@/shared/lib/appLook";
import { ICON_ART } from "@/shared/lib/iconArt";
import { AVATARS } from "@/shared/lib/avatarChoices";
import { compressImage } from "@/shared/lib/imageCompression";
import { hapticNotify, hapticSelection } from "@/shared/lib/native";
import { cn } from "@/shared/lib/utils";

const AppIcon = ({ id, url }: { id: string; url?: string }) => url
  ? <img src={url} alt="" className="h-16 w-16 rounded-[14px] object-cover" />
  : id in ICON_ART
  ? <img src={ICON_ART[id]} alt="" className="h-16 w-16 rounded-[14px] object-cover" />
  : id in ICON_THEMES
  ? <AppIconMark size={64} theme={id as keyof typeof ICON_THEMES} className="shadow-none" />
  : <img src={AVATARS.find((item) => item.id === id)?.src} alt="" className="h-16 w-16 rounded-[14px] object-cover" />;

/** Quita algo que has subido tú. */
const Remove = ({ label, onClick }: { label: string; onClick: () => void }) => (
  <button type="button" aria-label={label} onClick={onClick} className="absolute -right-3 -top-3 flex h-11 w-11 items-center justify-center focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
    <span className="flex h-6 w-6 items-center justify-center rounded-full bg-foreground text-background ring-2 ring-card"><X className="h-3.5 w-3.5" strokeWidth={3} /></span>
  </button>
);

const Add = ({ round, busy, onClick }: { round?: boolean; busy: boolean; onClick: () => void }) => (
  <button type="button" disabled={busy} onClick={onClick} aria-label={round ? "Añadir fotos" : "Añadir un icono"} className="flex flex-col items-center gap-2 transition-transform active:scale-95 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
    <span className={cn("flex h-16 w-16 items-center justify-center bg-secondary", round ? "rounded-full" : "rounded-[14px]")}>{busy ? <Spinner size="sm" label="Subiendo" /> : <ImagePlus className="h-6 w-6" />}</span>
    <span className="type-footnote">Añadir</span>
  </button>
);

const Group = ({ title, note, children }: { title: string; note: string; children: ReactNode }) => (
  <section aria-label={title} className="space-y-2">
    <h2 className="px-4 type-subhead font-semibold text-muted-foreground">{title}</h2>
    <div className="grid bg-card grid-cols-[repeat(auto-fill,minmax(76px,1fr))] gap-x-2 gap-y-4 rounded-[18px] p-4">{children}</div>
    <p className="px-4 type-footnote text-muted-foreground">{note}</p>
  </section>
);

/** Con marca, la gente lo puede elegir; apagado, no sale en Ajustes. */
const Toggle = ({ title, on, locked, round, onClick, children }: { title: string; on: boolean; locked?: boolean; round?: boolean; onClick: () => void; children: ReactNode }) => (
  <button type="button" role="checkbox" aria-checked={on} aria-label={title} disabled={locked} onClick={onClick}
    className="flex flex-col items-center gap-2 transition-transform active:scale-95 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
    <span className={cn("relative transition-opacity", !on && "opacity-35")}>
      <span className={cn("block overflow-hidden", round ? "rounded-full" : "rounded-[14px]")}>{children}</span>
      {on && <span aria-hidden="true" className="absolute -bottom-1.5 -right-1.5 flex h-6 w-6 items-center justify-center rounded-lg bg-[hsl(var(--brand))] text-background ring-2 ring-card"><Check className="h-3.5 w-3.5" strokeWidth={3} /></span>}
    </span>
    <span className="w-full truncate text-center type-footnote">{title}</span>
  </button>
);

/** Admin → Iconos y fotos (`AdminLookView` en la app). Cada toque se guarda solo. */
const AdminLook = () => {
  const [look, setLook] = useState<AppLook | null>(null);
  const [uploading, setUploading] = useState<"faces" | "icon" | null>(null);
  const iconFile = useRef<HTMLInputElement>(null);
  const file = useRef<HTMLInputElement>(null);
  const saving = useRef(Promise.resolve());

  useEffect(() => { void loadAppLook().then(setLook); }, []);
  if (!look) return null;

  const change = (next: AppLook) => {
    void hapticSelection();
    const before = look;
    setLook(next);
    // En orden: dos toques seguidos no se pisan.
    saving.current = saving.current.then(async () => {
      if (await saveAppLook(next)) return;
      setLook(before); void hapticNotify("error"); toast.error("No se pudo guardar", { id: "admin-look" });
    });
  };
  const flip = (list: string[], id: string) => (list.includes(id) ? list.filter((item) => item !== id) : [...list, id]);

  const upload = async (files: File[]) => {
    setUploading("faces");
    const urls: string[] = [];
    for (const image of files) {
      try {
        const small = await compressImage(image, { maxDimension: 512, quality: 0.85 });
        const ext = /^image\/(png|webp|gif)$/.exec(small.type)?.[1] ?? "jpg";
        const path = `avatars/${crypto.randomUUID()}.${ext}`;
        const { error } = await supabase.storage.from("site-assets").upload(path, small, { contentType: small.type });
        if (error) throw error;
        urls.push(supabase.storage.from("site-assets").getPublicUrl(path).data.publicUrl);
      } catch { /* se cuenta abajo */ }
    }
    setUploading(null);
    if (urls.length < files.length) { void hapticNotify("error"); toast.error("No se pudo subir alguna foto"); }
    if (urls.length) change({ ...look, faces: [...look.faces, ...urls] });
  };

  const uploadIcon = async (image: File) => {
    setUploading("icon");
    try {
      const id = `x${crypto.randomUUID().slice(0, 8)}`, path = `app-icons/${id}.png`;
      const { error } = await supabase.storage.from("site-assets").upload(path, await squareIcon(image), { contentType: "image/png" });
      if (error) throw error;
      const title = image.name.replace(/\.[^.]+$/, "").replace(/[_-]+/g, " ").trim().slice(0, 14) || "Nuevo";
      change({ ...look, icons: [...look.icons, { id, title, url: supabase.storage.from("site-assets").getPublicUrl(path).data.publicUrl }] });
    } catch { void hapticNotify("error"); toast.error("No se pudo subir el icono"); }
    setUploading(null);
  };
  const removeIcon = (id: string) => change({ ...look, icon: look.icon === id ? "autopilot" : look.icon, icons: look.icons.filter((item) => item.id !== id), icons_off: look.icons_off.filter((item) => item !== id) });
  const icons: { id: string; title: string; url?: string }[] = [...APP_ICONS, ...look.icons];

  return (
    <div className="mx-auto w-full max-w-3xl space-y-8 lg:max-w-none">
      <Group title="Icono predeterminado" note="Es el de quien no ha elegido otro. Cambia al abrir la app y el iPhone avisa de ello. En la App Store y recién instalada sale siempre el de Autopilot.">
        {icons.map(({ id, title, url }) => (
          <button key={id} type="button" aria-pressed={look.icon === id} aria-label={`Predeterminado: ${title}`} disabled={look.icon === id}
            onClick={() => change({ ...look, icon: id, icons_off: look.icons_off.filter((item) => item !== id) })}
            className="flex flex-col items-center gap-1.5 transition-transform active:scale-95 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
            <span className={cn("rounded-[19px] border-[2.5px] p-[3px]", look.icon === id ? "border-foreground" : "border-transparent")}><AppIcon id={id} url={url} /></span>
            <span className={cn("w-full truncate text-center type-footnote", look.icon === id && "font-semibold")}>{title}</span>
          </button>
        ))}
      </Group>

      <Group title="Iconos que se pueden elegir" note="Toca uno para quitarlo o ponerlo en Ajustes → Apariencia. Quien ya lo tenga, lo conserva. Los que añadas llegan a la gente con la siguiente versión de la app: Apple no deja ponerlos antes.">
        {APP_ICONS.map(({ id, title }) => (
          <Toggle key={id} title={title} on={!look.icons_off.includes(id)} locked={look.icon === id} onClick={() => change({ ...look, icons_off: flip(look.icons_off, id) })}><AppIcon id={id} /></Toggle>
        ))}
        {look.icons.map((item) => (
          <div key={item.id} className="flex flex-col items-center gap-2">
            <span className="relative"><AppIcon id={item.id} url={item.url} /><Remove label={`Quitar ${item.title || "el icono"}`} onClick={() => removeIcon(item.id)} /></span>
            <input aria-label="Nombre del icono" defaultValue={item.title} maxLength={14} placeholder="Nombre"
              onKeyDown={(e) => { if (e.key === "Enter") e.currentTarget.blur(); }}
              onBlur={(e) => { const title = e.target.value.trim(); if (title !== item.title) change({ ...look, icons: look.icons.map((other) => (other.id === item.id ? { ...other, title } : other)) }); }}
              className="w-full bg-transparent text-center type-footnote outline-none placeholder:text-muted-foreground focus-visible:underline" />
          </div>
        ))}
        <Add busy={uploading === "icon"} onClick={() => iconFile.current?.click()} />
      </Group>

      <Group title="Fotos de perfil" note="Las que salen al cambiar la foto, además de poder subir la suya. Las nuevas aparecen al momento, sin actualizar la app.">
        {AVATARS.map(({ id, title, src }) => (
          <Toggle key={id} round title={title} on={!look.faces_off.includes(id)} onClick={() => change({ ...look, faces_off: flip(look.faces_off, id) })}>
            <img src={src} alt="" className="h-16 w-16 object-cover" />
          </Toggle>
        ))}
        {look.faces.map((src, i) => (
          <div key={src} className="flex flex-col items-center gap-2">
            <span className="relative">
              <img src={src} alt="" className="h-16 w-16 rounded-full object-cover" />
              <Remove label={`Quitar la foto ${i + 1}`} onClick={() => change({ ...look, faces: look.faces.filter((item) => item !== src) })} />
            </span>
            <span className="type-footnote">Tuya</span>
          </div>
        ))}
        <Add round busy={uploading === "faces"} onClick={() => file.current?.click()} />
      </Group>
      <input ref={iconFile} type="file" accept="image/*" className="hidden" onChange={(e) => { const image = e.target.files?.[0]; e.target.value = ""; if (image) void uploadIcon(image); }} />
      <input ref={file} type="file" accept="image/*" multiple className="hidden" onChange={(e) => { const files = [...(e.target.files ?? [])]; e.target.value = ""; if (files.length) void upload(files); }} />
    </div>
  );
};

export default AdminLook;
