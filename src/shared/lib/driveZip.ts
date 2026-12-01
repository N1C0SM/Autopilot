/** Elementos del Drive necesarios para montar un ZIP con la misma estructura de carpetas. */
export type DriveNode = { id: string; parent_id: string | null; title: string; is_folder: boolean; kind?: string | null; file_path: string | null };
export type ZipEntry = { zipPath: string; storagePath: string };

export const zipSafeName = (name: string) => name.replace(/[\\/:*?"<>|]+/g, "-").trim() || "archivo";

const isFolder = (n: DriveNode) => n.is_folder || n.kind === "folder";

/** Recorre la carpeta y devuelve cada archivo con su ruta relativa dentro del ZIP (subcarpetas incluidas, nombres repetidos numerados). */
export const collectFolderEntries = (nodes: DriveNode[], folderId: string): ZipEntry[] => {
  const out: ZipEntry[] = [];
  const walk = (id: string, prefix: string) => {
    const used = new Set<string>();
    const unique = (base: string, ext: string) => {
      let name = `${base}${ext}`;
      for (let i = 2; used.has(name.toLowerCase()); i++) name = `${base} (${i})${ext}`;
      used.add(name.toLowerCase());
      return name;
    };
    for (const c of nodes.filter((x) => x.parent_id === id)) {
      if (isFolder(c)) walk(c.id, `${prefix}${unique(zipSafeName(c.title || "carpeta"), "")}/`);
      else if (c.file_path) {
        const ext = c.file_path.includes(".") ? `.${c.file_path.split(".").pop()}` : "";
        const base = zipSafeName((c.title || "archivo").replace(new RegExp(`${ext.replace(".", "\\.")}$`, "i"), ""));
        out.push({ zipPath: `${prefix}${unique(base, ext)}`, storagePath: c.file_path });
      }
    }
  };
  walk(folderId, "");
  return out;
};
