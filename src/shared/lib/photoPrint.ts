/** La huella de una foto: 24 × 24 grises (`PhotoPrint` en la app, mismos números). */
const SIDE = 24;
const TOLERANCE = 3;

/** Dos fotos son la misma si casi no se diferencian, aunque se hayan vuelto a comprimir. */
export const samePrint = (a: number[], b: number[]) =>
  a.length > 0 && a.length === b.length && a.reduce((sum, value, i) => sum + Math.abs(value - b[i]), 0) / a.length <= TOLERANCE;

export async function photoPrint(url: string): Promise<number[] | null> {
  try {
    const bitmap = await createImageBitmap(await (await fetch(url)).blob());
    const canvas = document.createElement("canvas");
    canvas.width = SIDE; canvas.height = SIDE;
    const ctx = canvas.getContext("2d");
    if (!ctx) return null;
    ctx.imageSmoothingQuality = "high";
    ctx.drawImage(bitmap, 0, 0, SIDE, SIDE);
    bitmap.close();
    const { data } = ctx.getImageData(0, 0, SIDE, SIDE);
    return Array.from({ length: SIDE * SIDE }, (_, i) => Math.round(data[i * 4] * 0.299 + data[i * 4 + 1] * 0.587 + data[i * 4 + 2] * 0.114));
  } catch { return null; }
}

/** La foto guardada que es la misma que esta, o `null`. */
export async function matchPhoto<T>(photo: string | null, saved: T[], urlOf: (item: T) => string | undefined): Promise<T | null> {
  const mine = photo ? await photoPrint(photo) : null;
  if (!mine) return null;
  for (const item of saved.slice(0, 40)) {
    const url = urlOf(item), print = url ? await photoPrint(url) : null;
    if (print && samePrint(mine, print)) return item;
  }
  return null;
}
