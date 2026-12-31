import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import HomeQuickMenu from "@/app/components/dashboard/HomeQuickMenu";

vi.mock("@/shared/lib/native", () => ({ hapticTap: vi.fn(), hapticSelection: vi.fn(), isNative: () => false }));

afterEach(cleanup);

describe("el «+» de la cabecera de Hoy", () => {
  it("abre «¿Qué hacemos?» con «Entrenar sin rutina», «Nueva rutina», «Mis rutinas» y «Editar mi semana», en ese orden", () => {
    vi.useFakeTimers();
    const actions = { onEmptyWorkout: vi.fn(), onNewRoutine: vi.fn(), onOpenRoutines: vi.fn(), onEditPlan: vi.fn(), onNutrition: vi.fn() };
    render(<HomeQuickMenu {...actions} />);
    const open = () => fireEvent.click(screen.getByRole("button", { name: "Entrenar y rutinas" }));

    open();
    expect(screen.getByText("¿Qué hacemos?")).toBeInTheDocument();
    const labels = ["Entrenar sin rutina", "Nueva rutina", "Mis rutinas", "Editar mi semana", "Nutrición"];
    const found = screen.getAllByRole("button").map((b) => b.textContent ?? "").filter((t) => labels.some((l) => t.startsWith(l)));
    expect(found.map((t) => labels.find((l) => t.startsWith(l)))).toEqual(labels);

    const steps: [string, () => void][] = [
      ["Entrenar sin rutina", actions.onEmptyWorkout],
      ["Nueva rutina", actions.onNewRoutine],
      ["Mis rutinas", actions.onOpenRoutines],
      ["Editar mi semana", actions.onEditPlan],
      ["Nutrición", actions.onNutrition],
    ];
    for (const [label, handler] of steps) {
      if (!screen.queryByText("¿Qué hacemos?")) open();
      fireEvent.click(screen.getByRole("button", { name: new RegExp(`^${label}`) }));
      vi.advanceTimersByTime(300);
      expect(handler).toHaveBeenCalledOnce();
    }
    vi.useRealTimers();
  });
});
