import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import HomeOverview from "@/app/components/dashboard/HomeOverview";

const mocks = vi.hoisted(() => ({
  hapticTap: vi.fn(),
  hapticSelection: vi.fn(),
  ios: false,
  isNative: vi.fn().mockReturnValue(false),
  /** Portada de IA devuelta por useSessionCover (null = sin portada aún). */
  cover: null as string | null,
}));
vi.mock("@/shared/lib/native", () => ({ hapticTap: mocks.hapticTap, hapticSelection: mocks.hapticSelection, isNative: mocks.isNative }));
vi.mock("@/shared/lib/platform", () => ({ isIOSNative: () => mocks.ios }));
// La portada de IA y los metadatos de ejercicios son red: aquí lo que se prueba es
// el respaldo (la foto del día siempre es real), no la edge function.
vi.mock("@/shared/hooks/useSessionCover", () => ({ useSessionCover: () => mocks.cover }));
vi.mock("@/shared/hooks/useExerciseMetadata", () => ({ useExerciseMetadata: () => ({ byId: {}, byName: {} }) }));

beforeEach(() => {
  vi.clearAllMocks();
  mocks.ios = false;
  mocks.cover = null;
});
afterEach(() => { cleanup(); vi.useRealTimers(); });

const DAYS = ["Lunes", "Martes", "Miércoles", "Jueves", "Viernes", "Sábado", "Domingo"];
const today = DAYS[(new Date().getDay() + 6) % 7];
/** Domingo 4 de octubre de 2026: la semana va del lunes 28 de septiembre al domingo 4. */
const SUNDAY = new Date("2026-10-04T12:00:00");


describe("dashboard home overview", () => {
  it("opens like the iPhone: «Autopilot» over «Hoy» and the day's session card with Empezar and Ver sesión", () => {
    vi.useFakeTimers({ toFake: ["Date"] });
    vi.setSystemTime(SUNDAY);
    const onStartWorkout = vi.fn();
    render(
      <HomeOverview
        dayPlans={[{ day: "Domingo", type: "gimnasio", routine_name: "Pull B", muscle_focus: "Espalda · Bíceps", exercises: [{ exercise_id: "squat", name: "Sentadilla", series: 3, reps: 8, weight: "", rest: "90 s" }] }]}
        onNavigate={vi.fn()}
        onStartWorkout={onStartWorkout}
        profileName="Nicolás Pérez"
      />,
    );
    expect(screen.getByText("Autopilot")).toBeVisible();
    expect(screen.getByRole("heading", { level: 2, name: "Hoy" })).toBeVisible();
    const card = screen.getByRole("button", { name: "Ver la sesión Pull B · Espalda y bíceps" });
    expect(within(card).getByText("Sesión de hoy")).toBeVisible();
    expect(within(card).getByText("Pull B")).toBeVisible();
    expect(screen.getByRole("button", { name: "Ver sesión" })).toBeVisible();
    fireEvent.click(screen.getByRole("button", { name: /^Empezar Pull B/ }));
    expect(onStartWorkout).toHaveBeenCalled();
  });

  it("keeps the iPhone order under the card: Esta semana, Último escáner, Mejores marcas and Accesos rápidos", () => {
    render(<HomeOverview dayPlans={[{ day: today, type: "gimnasio", routine_name: "Full Body A", exercises: [] }]} onNavigate={vi.fn()} />);
    const text = document.body.textContent ?? "";
    const order = ["Esta semana", "Último escáner", "Mejores marcas", "Accesos rápidos"].map((t) => text.indexOf(t));
    expect(order.every((i) => i >= 0)).toBe(true);
    expect([...order].sort((a, b) => a - b)).toEqual(order);
  });

  it("starts the session in one tap from the gold «Empezar» pill", () => {
    const onStartWorkout = vi.fn();
    render(
      <HomeOverview
        dayPlans={[{ day: today, type: "gimnasio", routine_name: "Pull B", exercises: [{ exercise_id: "row", name: "Remo", series: 3, reps: 8, weight: "", rest: "90 s" }] }]}
        onNavigate={vi.fn()}
        onStartWorkout={onStartWorkout}
      />,
    );

    const start = screen.getByRole("button", { name: "Empezar Pull B" });
    expect(start).toHaveTextContent("Empezar");
    fireEvent.click(start);
    expect(onStartWorkout).toHaveBeenCalledWith(today);
    expect(screen.queryByRole("dialog")).not.toBeInTheDocument();
  });

  it("prefers the session cover when there is one", () => {
    const { container } = render(
      <HomeOverview dayPlans={[{ day: today, type: "gimnasio", cover_url: "https://cdn.example.com/cover.jpg", exercises: [{ exercise_id: "row", name: "Remo", series: 3, reps: 8, weight: "", rest: "90 s" }] }]} onNavigate={vi.fn()} />,
    );
    expect(container.querySelector("img")).toHaveAttribute("src", "https://cdn.example.com/cover.jpg");
  });

  it("sums up the day in three honest figures that open Nutrición and Entrenar", () => {
    const onNavigate = vi.fn();
    const onOpenPlan = vi.fn();
    render(
      <HomeOverview
        dayPlans={[
          { day: "Lunes", type: "gimnasio", exercises: [] },
          { day: "Martes", type: "gimnasio", exercises: [] },
          { day: "Miércoles", type: "actividad", sport: "Correr", duration: "30 min" },
        ]}
        onNavigate={onNavigate}
        onOpenPlan={onOpenPlan}
        completedDays={["Lunes"]}
        completedThisWeek={1}
        macros={{ protein: 150, carbs: 250, fats: 70, calories: 2230 }}
      />,
    );

    const figures = screen.getByRole("region", { name: "Tu día" });
    const kcal = within(figures).getByRole("button", { name: "Calorías: 2.230 kcal al día" });
    expect(within(kcal).getByText("2.230")).toHaveClass("type-figure");
    expect(within(figures).getByRole("button", { name: "Proteína: 150 g al día" })).toBeVisible();
    const sessions = within(figures).getByRole("button", { name: "Sesiones: 1 de 3 esta semana" });
    fireEvent.click(kcal);
    expect(onNavigate).toHaveBeenLastCalledWith("nutrition");
    fireEvent.click(sessions);
    expect(onOpenPlan).toHaveBeenCalledOnce();
  });

  it("says the session is logged even when the day's completion is not in the plan", () => {
    render(<HomeOverview dayPlans={[{ day: "Lunes", type: "gimnasio", exercises: [] }]} completedToday onNavigate={vi.fn()} />);
    expect(screen.getByText("Entreno hecho")).toBeVisible();
    expect(screen.getByText("Hecho")).toBeVisible();
  });

  it("sums up the session with its exercises and an approximate length", () => {
    render(
      <HomeOverview
        dayPlans={[{
          day: today,
          type: "gimnasio",
          routine_name: "Pull B",
          exercises: [
            { exercise_id: "row", name: "Remo", series: 4, reps: 8, weight: "", rest: "2 min", muscle_group: "Espalda" },
            { exercise_id: "curl", name: "Curl", series: 3, reps: 12, weight: "", rest: "90 s", muscle_group: "Bíceps" },
          ],
        }]}
        onNavigate={vi.fn()}
      />,
    );

    const card = screen.getByRole("button", { name: "Ver la sesión Pull B" });
    expect(within(card).getByText("20 min")).toBeVisible();
    expect(within(card).getByText("2 ejercicios")).toBeVisible();
    // Sin foco en el plan, los músculos salen de sus ejercicios.
    expect(within(card).getByText("Espalda y bíceps")).toBeVisible();
  });

  it("never rests just because of the weekday", () => {
    vi.useFakeTimers({ toFake: ["Date"] });
    vi.setSystemTime(new Date("2026-10-07T12:00:00")); // miércoles
    render(<HomeOverview dayPlans={[{ day: "Viernes", type: "gimnasio", routine_name: "Pull B", exercises: [] }]} onNavigate={vi.fn()} />);

    expect(screen.getByRole("button", { name: "Ver la sesión Pull B" })).toBeVisible();
    expect(screen.queryByText(/descans/i)).not.toBeInTheDocument();
  });

  it("offers the same mark-complete action for a planned activity", async () => {
    const onCompleteActivity = vi.fn().mockResolvedValue(true);
    render(
      <HomeOverview
        dayPlans={[{ day: "Lunes", type: "actividad", sport: "Correr", intensity: "Media", duration: "30 min" }]}
        onNavigate={vi.fn()}
        onCompleteActivity={onCompleteActivity}
      />,
    );
    fireEvent.click(screen.getByRole("button", { name: "Ver la sesión Correr" }));
    expect(screen.getAllByText("30 min").length).toBeGreaterThan(0);
    fireEvent.click(screen.getByRole("button", { name: "Marcar actividad como hecha" }));
    await waitFor(() => expect(onCompleteActivity).toHaveBeenCalledWith("Lunes"));
  });

  it("offers «Editar plan» when the plan has no sessions yet", () => {
    const onEditRoutine = vi.fn();
    render(<HomeOverview dayPlans={[{ day: "Lunes", type: "descanso" } as never]} onNavigate={vi.fn()} onEditRoutine={onEditRoutine} />);
    expect(screen.getByText("Sin sesiones")).toBeVisible();
    fireEvent.click(screen.getByRole("button", { name: "Editar plan" }));
    expect(onEditRoutine).toHaveBeenCalledOnce();
  });

  it("never mentions the paid plan and shows no dashes without nutrition targets", () => {
    const props = { dayPlans: [{ day: today, type: "gimnasio" as const, exercises: [] }], onNavigate: vi.fn(), nutrition: false };
    for (const ios of [false, true]) {
      mocks.ios = ios;
      render(<HomeOverview {...props} />);
      expect(screen.queryByText(/Plus/)).not.toBeInTheDocument();
      expect(screen.getByRole("button", { name: "Calorías: por calcular" })).toBeVisible();
      expect(screen.queryByText("—")).not.toBeInTheDocument();
      cleanup();
    }
  });
});
