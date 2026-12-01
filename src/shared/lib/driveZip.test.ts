import { describe, expect, it } from "vitest";
import { collectFolderEntries } from "@/shared/lib/driveZip";

const n = (id: string, parent_id: string | null, title: string, file_path: string | null = null) =>
  ({ id, parent_id, title, is_folder: !file_path, file_path });

describe("collectFolderEntries", () => {
  it("mantiene la estructura de subcarpetas y numera nombres repetidos", () => {
    const nodes = [
      n("root", null, "Ejercicios"),
      n("g", "root", "Gimnasio"),
      n("p", "g", "Pecho"),
      n("f1", "p", "Press banca", "x/a.mp4"),
      n("f2", "p", "Press banca", "x/b.mp4"),
      n("f3", "root", "Intro", "x/c.pdf"),
    ];
    expect(collectFolderEntries(nodes, "root").map((e) => e.zipPath).sort()).toEqual([
      "Gimnasio/Pecho/Press banca (2).mp4",
      "Gimnasio/Pecho/Press banca.mp4",
      "Intro.pdf",
    ]);
  });
});
