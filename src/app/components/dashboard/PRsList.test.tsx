import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import PRsList from "@/app/components/dashboard/PRsList";

const mocks = vi.hoisted(() => ({ limit: vi.fn(), exercises: vi.fn() }));

vi.mock("@/shared/integrations/supabase/client", () => ({
  supabase: {
    from: (table: string) => table === "exercises"
      ? {
          select: () => ({
            order: () => ({ order: () => ({ range: mocks.exercises }) }),
            in: () => Promise.resolve({ data: [], error: null }),
          }),
        }
      : { select: () => ({ eq: () => ({ order: () => ({ limit: mocks.limit }) }) }) },
  },
}));

beforeEach(() => {
  cleanup();
  localStorage.clear();
  vi.clearAllMocks();
  mocks.exercises.mockResolvedValue({ data: [], error: null });
});
afterEach(cleanup);

describe("personal records", () => {
  it("keeps the best estimated 1RM per exercise and shows weight, reps and 1RM", async () => {
    mocks.limit.mockResolvedValue({
      data: [
        { id: "a", exercise_name: "Press banca", weight: 80, reps: 5, estimated_1rm: 93, achieved_at: "2026-10-01T10:00:00Z" },
        { id: "b", exercise_name: "Press banca", weight: 70, reps: 5, estimated_1rm: 82, achieved_at: "2026-09-01T10:00:00Z" },
        { id: "c", exercise_name: "Sentadilla", weight: 100, reps: 3, estimated_1rm: 110, achieved_at: "2026-10-02T10:00:00Z" },
      ],
      error: null,
    });
    render(<PRsList userId="user" />);

    expect(await screen.findByText("Press banca")).toBeVisible();
    expect(screen.getByText("80 kg × 5")).toBeVisible();
    expect(screen.getByText(/1RM ~93 kg/)).toBeVisible();
    expect(screen.queryByText("70 kg × 5")).not.toBeInTheDocument();
    expect(screen.getByText("Sentadilla")).toBeVisible();
  });

  it("leads with the best estimated 1RM", async () => {
    mocks.limit.mockResolvedValue({
      data: [
        { id: "a", exercise_name: "Press banca", weight: 80, reps: 5, estimated_1rm: 93, achieved_at: "2026-10-01T10:00:00Z" },
        { id: "c", exercise_name: "Sentadilla", weight: 100, reps: 3, estimated_1rm: 110, achieved_at: "2026-10-02T10:00:00Z" },
      ],
      error: null,
    });
    render(<PRsList userId="user" />);

    const hero = await screen.findByRole("region", { name: "Tu mejor marca" });
    expect(hero).toHaveTextContent("110");
    expect(hero).toHaveTextContent("1RM estimado en Sentadilla");
  });

  it("shows an exercise renamed in the library once, with its current name and best mark", async () => {
    mocks.limit.mockResolvedValue({
      data: [
        { id: "a", exercise_name: "Press banca", weight: 80, reps: 5, estimated_1rm: 93, achieved_at: "2026-10-01T10:00:00Z" },
        { id: "b", exercise_name: "Press de banca", weight: 75, reps: 5, estimated_1rm: 87, achieved_at: "2026-11-01T10:00:00Z" },
      ],
      error: null,
    });
    // La ficha actual guarda el nombre anterior como alias (lo hace el renombre en el admin).
    mocks.exercises.mockResolvedValue({
      data: [{ id: "press", name: "Press de banca", alt_names: ["Press banca"], image_url: null }],
      error: null,
    });
    render(<PRsList userId="user" />);

    expect(await screen.findByText("Press de banca")).toBeVisible();
    expect(screen.queryByText("Press banca")).not.toBeInTheDocument();
    expect(screen.getByText("80 kg × 5")).toBeVisible();
    expect(screen.queryByText("75 kg × 5")).not.toBeInTheDocument();
  });

  it("shows the empty state when there are no records", async () => {
    mocks.limit.mockResolvedValue({ data: [], error: null });
    render(<PRsList userId="user" />);

    expect(await screen.findByRole("heading", { name: "Tu primer récord está a un entreno" })).toBeVisible();
    expect(screen.getByText("Tu mejor marca de cada ejercicio")).toBeVisible();
  });
});
