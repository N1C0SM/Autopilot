import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import RoutineEditor from "@/app/components/dashboard/RoutineEditor";

vi.mock("@/shared/lib/native", () => ({ hapticSelection: vi.fn(), hapticTap: vi.fn(), isNative: () => false }));
vi.mock("@/app/components/dashboard/ExercisePicker", () => ({
  default: ({ open, onPick, onOpenChange }: { open: boolean; onPick: (list: unknown[]) => void; onOpenChange: (open: boolean) => void }) =>
    open ? <button type="button" onClick={() => { onPick([{ exercise_id: "e", name: "Press banca", series: 3, reps: 10, weight: "", rest: "90s" }]); onOpenChange(false); }}>Elegir press</button> : null,
}));
afterEach(cleanup);

describe("crear una rutina entera", () => {
  it("portada, nombre y sesiones: cada una se abre desde su fila y se guardan juntas", async () => {
    const onSave = vi.fn().mockResolvedValue(true);
    render(<RoutineEditor open onOpenChange={vi.fn()} onSave={onSave} onUploadCover={vi.fn().mockResolvedValue("https://x/foto.jpg")} />);
    fireEvent.change(screen.getByLabelText("Nombre de la rutina"), { target: { value: "Mi PPL" } });
    fireEvent.change(screen.getByLabelText("Foto de portada"), { target: { files: [new File(["x"], "a.jpg", { type: "image/jpeg" })] } });
    await screen.findByRole("button", { name: "Cambiar foto" });
    for (const [open, title] of [[/^Sesión 1/, "Push"], ["Añadir otra sesión", "Pull"]] as const) {
      fireEvent.click(screen.getByRole("button", { name: open }));
      fireEvent.change(screen.getByLabelText(/Nombre de la sesión/), { target: { value: title } });
      fireEvent.click(screen.getByRole("button", { name: "Añadir ejercicios" }));
      fireEvent.click(await screen.findByText("Elegir press"));
      fireEvent.click(screen.getByRole("button", { name: "Listo" }));
      expect(screen.getByRole("button", { name: new RegExp(`^${title}, 1 ejercicio · 3 series`) })).toBeInTheDocument();
    }
    fireEvent.click(screen.getByRole("button", { name: "Guardar rutina" }));
    await waitFor(() => expect(onSave).toHaveBeenCalled());
    const saved = onSave.mock.calls[0][0] as { name: string; cover: string; sessions: { day: string; title: string }[] };
    expect(saved).toMatchObject({ name: "Mi PPL", cover: "https://x/foto.jpg" });
    expect(saved.sessions.map((s) => [s.day, s.title])).toEqual([["Lunes", "Push"], ["Martes", "Pull"]]);
  });
});
