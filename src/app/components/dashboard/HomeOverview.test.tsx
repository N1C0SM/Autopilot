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
  it("opens like the iPhone: the date and the day's cover with one action, Empezar", () => {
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
    expect(screen.getByText(/4 de octubre$/)).toBeVisible();
    expect(screen.getByText(/^Espalda y bíceps/)).toBeVisible();
    expect(screen.queryByText("3 × 8")).toBeNull();
    expect(screen.getAllByRole("heading", { level: 2, name: "Hoy" })[0]).toBeVisible();
    const card = screen.getByRole("group", { name: "Pull B · Espalda y bíceps" });
    expect(within(card).getByText("Pull B")).toBeVisible();
    expect(screen.queryByRole("button", { name: /^Ver la sesión/ })).toBeNull();
    expect(screen.queryByRole("button", { name: "Ver sesión" })).toBeNull();
    fireEvent.click(screen.getByRole("button", { name: /^Empezar Pull B/ }));
    expect(onStartWorkout).toHaveBeenCalled();
  });

  it("shows nutrition and the scan under the cover, with or without its own tab", () => {
    const plans = [{ day: today, type: "gimnasio" as const, routine_name: "Full Body A", exercises: [] }];
    const { rerender } = render(<HomeOverview dayPlans={plans} onNavigate={vi.fn()} onOpenScan={vi.fn()} />);
    expect(screen.getByRole("button", { name: /^Nutrición/ })).toBeVisible();
    expect(screen.getByRole("button", { name: /^Escáner/ })).toBeVisible();
    expect(screen.queryByText("Últimos entrenos")).toBeNull();
    rerender(<HomeOverview dayPlans={plans} onNavigate={vi.fn()} onOpenScan={vi.fn()} nutrition />);
    expect(screen.getByRole("button", { name: /^Nutrición/ })).toBeVisible();
  });

  it("with your meals ready, says what to eat now and nothing once all are done", () => {
    vi.useFakeTimers({ toFake: ["Date"] }); vi.setSystemTime(new Date("2026-10-04T14:00:00"));
    const plans = [{ day: "Lunes", type: "gimnasio" as const, routine_name: "Full Body A", exercises: [] }];
    const meals = [{ name: "Comida", description: "Pollo con arroz" }];
    const macros = { calories: 2000, protein: 150, carbs: 200, fats: 60 } as never;
    render(<HomeOverview dayPlans={plans} meals={meals} macros={macros} onNavigate={vi.fn()} nutrition userId="u" />);
    expect(screen.getByRole("button", { name: /^Comida/ })).toHaveTextContent("Pollo con arroz");
    cleanup();
    localStorage.setItem("meals_done_u_2026-10-4", JSON.stringify(["Comida"]));
    render(<HomeOverview dayPlans={plans} meals={meals} macros={macros} onNavigate={vi.fn()} nutrition userId="u" />);
    expect(screen.queryByText("Pollo con arroz")).toBeNull();
    localStorage.clear();
  });

  it("says in the nutrition card what Plus adds, only without Plus", () => {
    const plans = [{ day: today, type: "gimnasio" as const, routine_name: "Full Body A", exercises: [] }];
    const { rerender } = render(<HomeOverview dayPlans={plans} onNavigate={vi.fn()} onUpgrade={vi.fn()} />);
    expect(screen.getByRole("button", { name: /^Nutrición/ })).toHaveTextContent("Tus comidas del día, ya preparadas");
    rerender(<HomeOverview dayPlans={plans} onNavigate={vi.fn()} />);
    expect(screen.queryByText(/ya preparadas/)).toBeNull();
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

  it("a swipe slides to the next day and never starts the session", () => {
    vi.useFakeTimers({ toFake: ["Date"] });
    vi.setSystemTime(new Date("2026-12-29T10:00:00")); // martes
    const onStartWorkout = vi.fn();
    render(<HomeOverview dayPlans={[{ day: "Lunes", type: "gimnasio", routine_name: "Pull B", exercises: [{ exercise_id: "row", name: "Remo", series: 3, reps: 8, weight: "", rest: "90 s" }] }]} onNavigate={vi.fn()} onStartWorkout={onStartWorkout} />);
    const start = screen.getByRole("button", { name: /^Empezar Pull B/ });
    fireEvent.touchStart(start, { touches: [{ clientX: 300, clientY: 300 }] });
    fireEvent.touchMove(start, { touches: [{ clientX: 280, clientY: 300 }] });
    fireEvent.touchEnd(start);
    fireEvent.click(start);
    expect(onStartWorkout).not.toHaveBeenCalled();
    fireEvent.touchStart(start, { touches: [{ clientX: 300, clientY: 300 }] });
    fireEvent.touchMove(start, { touches: [{ clientX: 150, clientY: 300 }] });
    fireEvent.touchEnd(start);
    expect(screen.getByRole("button", { name: /30/, pressed: true })).toBeVisible();
    expect(onStartWorkout).not.toHaveBeenCalled();
  });

  it("the cover shows the exercise's own figure, never a stock cover photo", () => {
    render(<HomeOverview dayPlans={[{ day: today, type: "gimnasio", cover_url: "https://cdn.example.com/cover.jpg", exercises: ["Sentadilla", "Press banca"].map((name) => ({ exercise_id: name, name, series: 3, reps: 8, weight: "", rest: "90 s" })) }]} onNavigate={vi.fn()} />);
    const card = screen.getByRole("group", { name: /^(?!Esta semana)/ });
    expect(card.querySelector("img")).toHaveAttribute("src", "/figuras/poster/press-banca.webp");
    expect(card.querySelector("[data-cover]")).toHaveClass("cover-light");
  });

  it("with today done, rests and shows the next session below", () => {
    vi.useFakeTimers({ toFake: ["Date"] });
    vi.setSystemTime(new Date("2026-12-29T10:00:00"));
    const session = (day: string, name: string) => ({ day, type: "gimnasio" as const, routine_name: name, exercises: [{ exercise_id: "row", name: "Remo", series: 3, reps: 8, weight: "", rest: "90 s" }] });
    render(<HomeOverview dayPlans={[session("Lunes", "Push"), session("Martes", "Pull")]} completedToday completedDays={["Lunes"]} doneByDate={{ "2026-12-29": ["Lunes"] }} onNavigate={vi.fn()} />);
    expect(screen.getByText("Completado. Lo próximo, Pull.")).toBeVisible();
    expect(screen.queryByRole("button", { name: /^Empezar/ })).toBeNull();
  });

  it("opens Nutrición from its card", () => {
    const onNavigate = vi.fn();
    render(
      <HomeOverview
        dayPlans={[
          { day: "Lunes", type: "gimnasio", exercises: [] },
          { day: "Martes", type: "gimnasio", exercises: [] },
          { day: "Miércoles", type: "actividad", sport: "Correr", duration: "30 min" },
        ]}
        onNavigate={onNavigate}
        completedDays={["Lunes"]}
        completedThisWeek={1}
        macros={{ protein: 150, carbs: 250, fats: 70, calories: 2230 }}
      />,
    );

    const meals = screen.getByRole("button", { name: /^Nutrición/ });
    expect(within(meals).getByText("2.230")).toBeVisible();
    fireEvent.click(meals);
    expect(onNavigate).toHaveBeenLastCalledWith("nutrition");
  });

  it("says the session is logged even when the day's completion is not in the plan", () => {
    render(<HomeOverview dayPlans={[{ day: "Lunes", type: "gimnasio", exercises: [] }]} completedToday onNavigate={vi.fn()} />);
    expect(screen.getByText("Hoy ya has entrenado")).toBeVisible();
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

    const card = screen.getByRole("group", { name: "Pull B" });
    expect(within(card).getByText(/20\smin$/)).toBeVisible();
  });

  it("never rests just because of the weekday", () => {
    vi.useFakeTimers({ toFake: ["Date"] });
    vi.setSystemTime(new Date("2026-10-07T12:00:00")); // miércoles
    render(<HomeOverview dayPlans={[{ day: "Viernes", type: "gimnasio", routine_name: "Pull B", exercises: [] }]} onNavigate={vi.fn()} />);

    expect(screen.getByRole("group", { name: "Pull B" })).toBeVisible();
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
    fireEvent.click(screen.getByRole("button", { name: "Ver la actividad Correr" }));
    expect(screen.getAllByText("30 min").length).toBeGreaterThan(0);
    fireEvent.click(screen.getByRole("button", { name: "Marcar actividad como hecha" }));
    await waitFor(() => expect(onCompleteActivity).toHaveBeenCalledWith("Lunes"));
  });

  it("offers «Editar mi semana» when the plan has no sessions yet", () => {
    const onEditRoutine = vi.fn();
    render(<HomeOverview dayPlans={[{ day: "Lunes", type: "descanso" } as never]} onNavigate={vi.fn()} onEditRoutine={onEditRoutine} />);
    expect(screen.getByText("Sin sesiones")).toBeVisible();
    fireEvent.click(screen.getByRole("button", { name: "Editar mi semana" }));
    expect(onEditRoutine).toHaveBeenCalledOnce();
  });

  it("never mentions the paid plan and shows no dashes without nutrition targets", () => {
    const props = { dayPlans: [{ day: today, type: "gimnasio" as const, exercises: [] }], onNavigate: vi.fn(), nutrition: false };
    for (const ios of [false, true]) {
      mocks.ios = ios;
      render(<HomeOverview {...props} />);
      expect(screen.queryByText(/Plus/)).not.toBeInTheDocument();
      expect(screen.getByText("Calcula tus macros")).toBeVisible();
      expect(screen.queryByText("—")).not.toBeInTheDocument();
      cleanup();
    }
  });
});
