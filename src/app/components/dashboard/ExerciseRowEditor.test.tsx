import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import ExerciseRowEditor from "@/app/components/dashboard/ExerciseRowEditor";
import { addRoutineSet, removeRoutineSet, setTarget, withRoutineSetKind, withSetTarget } from "@/shared/lib/planEditorValues";
import { createWorkoutSetLogs } from "@/shared/lib/workoutSet";
import type { GymExerciseEntry } from "@/shared/types/training";

vi.mock("@/shared/lib/native", () => ({ hapticSelection: vi.fn(), hapticTap: vi.fn(), isNative: () => false }));

afterEach(cleanup);

const base = { exercise_id: "e1", name: "Remo con barra", series: 3, reps: "8-12", weight: "60", rest: "75 s" } as unknown as GymExerciseEntry;

const show = (ex: Partial<GymExerciseEntry> = {}, onChange = vi.fn()) => {
  render(<ExerciseRowEditor ex={{ ...base, ...ex } as GymExerciseEntry} index={0} total={1} onChange={onChange} onMove={vi.fn()} onRemove={vi.fn()} />);
  return onChange;
};

describe("ejercicio del editor de rutina, como en el tracker", () => {
  it("enseña la tabla de series sin abrir nada y lo guardado tal cual", () => {
    const onChange = show();
    for (const n of [1, 2, 3]) {
      expect(screen.getByLabelText(`Peso de la serie ${n} de Remo con barra`)).toHaveValue("60");
      expect(screen.getByLabelText(`Repeticiones de la serie ${n} de Remo con barra`)).toHaveValue("8-12");
    }
    expect(screen.getByRole("button", { name: "Descanso de Remo con barra: 75 s" })).toBeInTheDocument();
    const cell = screen.getByLabelText("Peso de la serie 1 de Remo con barra");
    fireEvent.focus(cell);
    fireEvent.blur(cell);
    expect(onChange).not.toHaveBeenCalled();
  });

  it("escribir en la primera serie rellena las demás, con coma en pantalla y punto al guardar", () => {
    const onChange = show();
    fireEvent.change(screen.getByLabelText("Peso de la serie 1 de Remo con barra"), { target: { value: "62,5" } });
    expect(onChange).toHaveBeenLastCalledWith(expect.objectContaining({ weight: "62.5", reps: "8-12", rest: "75 s", set_targets: null }));
  });

  it("cada serie puede llevar lo suyo y las anteriores no cambian", () => {
    const onChange = show();
    fireEvent.change(screen.getByLabelText("Repeticiones de la serie 3 de Remo con barra"), { target: { value: "6" } });
    const next = onChange.mock.lastCall?.[0] as GymExerciseEntry;
    expect(next.set_targets?.map((t) => t.reps)).toEqual(["8-12", "8-12", "6"]);
    expect(next.reps).toBe("8-12");
  });

  it("los isométricos conservan la «s»", () => {
    const onChange = show({ reps: "30s" as unknown as number });
    fireEvent.change(screen.getByLabelText("Segundos de la serie 1 de Remo con barra"), { target: { value: "45" } });
    expect(onChange).toHaveBeenLastCalledWith(expect.objectContaining({ reps: "45s" }));
  });

  it("«Añadir serie» copia la última y ✕ quita la suya con su tipo", () => {
    const onChange = show();
    fireEvent.click(screen.getByRole("button", { name: "Añadir serie" }));
    expect(onChange).toHaveBeenLastCalledWith(expect.objectContaining({ series: 4, weight: "60" }));
    const mixed = withRoutineSetKind(withSetTarget(base, 1, { weight: "70" }), 0, "warmup");
    const without = removeRoutineSet(mixed, 0);
    expect(without).toMatchObject({ series: 2, weight: "70", set_targets: null, set_kinds: ["normal", "normal"] });
    expect(removeRoutineSet({ ...base, series: 1 }, 0).series).toBe(1);
    expect(setTarget(addRoutineSet(withSetTarget(base, 2, { weight: "50" })), 3).weight).toBe("50");
  });

  it("el entreno empieza con los kilos y reps de cada serie", () => {
    const ex = withSetTarget({ ...base, reps: 10 }, 2, { weight: "50", reps: "6" });
    expect(createWorkoutSetLogs([ex])["Remo con barra"].map((s) => [s.weight, s.reps])).toEqual([["60", 10], ["60", 10], ["50", 6]]);
  });
});
