import { act, cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import MealsList from "@/app/components/dashboard/MealsList";
import { useMealPhoto } from "@/shared/hooks/useSessionCover";

const mocks = vi.hoisted(() => ({
  hapticTap: vi.fn(), hapticNotify: vi.fn(),
  isNative: vi.fn().mockReturnValue(false),
  invoke: vi.fn(),
}));
vi.mock("@/shared/lib/native", () => ({ hapticTap: mocks.hapticTap, hapticNotify: mocks.hapticNotify, isNative: mocks.isNative }));
// La foto de cada plato la resuelve `session-cover`: se controla aquí para que el test sea
// determinista y para poder dejar una petición «en camino» (que es cuando se colaba la vieja).
vi.mock("@/shared/integrations/supabase/client", () => ({
  supabase: { functions: { invoke: mocks.invoke } },
}));

beforeEach(() => {
  cleanup();
  localStorage.clear();
  vi.clearAllMocks();
  mocks.invoke.mockResolvedValue({ data: { url: null }, error: null });
});
afterEach(cleanup);

describe("meal check-ins", () => {
  it("adds each checked meal's macros and all of them add up to the daily target", () => {
    const meals = [{ name: "Desayuno", description: "Avena" }, { name: "Cena", description: "Pescado" }];
    render(<MealsList meals={meals} macros={{ protein: 140, carbs: 220, fats: 65 }} />);
    expect(screen.getByRole("img", { name: "0 de 2.025 kcal" })).toBeVisible();
    fireEvent.click(screen.getByRole("button", { name: "Marcar Desayuno como hecha" }));
    expect(screen.getByText("de 2.025 kcal")).toBeVisible();
    expect(screen.getByRole("listitem", { name: "Proteína: 70 de 140 gramos" })).toBeVisible();
    fireEvent.click(screen.getByRole("button", { name: "Marcar Cena como hecha" }));
    expect(screen.getByRole("listitem", { name: "Proteína: 140 de 140 gramos" })).toBeVisible();
    expect(screen.getByRole("listitem", { name: "Hidratos: 220 de 220 gramos" })).toBeVisible();
    expect(screen.getByRole("listitem", { name: "Grasas: 65 de 65 gramos" })).toBeVisible();
    // Minimalista: el anillo sin textos de relleno debajo.
    expect(screen.queryByText(/Es una estimación/)).not.toBeInTheDocument();
    expect(screen.getByText("2 de 2")).toBeVisible();
    expect(screen.getAllByText("Día completo")).toHaveLength(1);
  });
  it("flags existing invalid targets while preserving the saved meal", () => {
    render(<MealsList meals={[{ name: "Cena", description: "Guardada" }]} macros={{ protein: 50, carbs: 100, fats: 500 }} />);
    expect(screen.getByRole("alert")).toHaveTextContent("pendientes de revisión");
    expect(screen.getByRole("button", { name: "Ver detalle de Cena" })).toBeVisible();
    expect(screen.queryByText("kcal de objetivo diario")).not.toBeInTheDocument();
  });
  it("gives lightweight feedback when a meal is checked and persists the check-in", () => {
    render(<MealsList meals={[{ name: "Desayuno", description: "Avena y yogur" }]} />);
    const meal = screen.getByRole("button", { name: /Marcar Desayuno/ });

    expect(meal).toHaveAttribute("aria-pressed", "false");
    fireEvent.click(meal);

    expect(meal).toHaveAttribute("aria-pressed", "true");
    expect(mocks.hapticTap).toHaveBeenCalledTimes(1);
    expect(localStorage.getItem(`meals_done_${new Date().getFullYear()}-${new Date().getMonth() + 1}-${new Date().getDate()}`))
      .toBe(JSON.stringify(["Desayuno"]));
  });

  it("explains missing personalized targets and opens profile without inventing macros", () => {
    const onOpenProfile = vi.fn();
    render(
      <MealsList
        meals={[{ name: "Comida", description: "Plato equilibrado" }]}
        macros={null}
        onOpenProfile={onOpenProfile}
      />,
    );

    expect(screen.getByText("Añade tu peso")).toBeVisible();
    expect(screen.getByText(/Con tu peso calculamos tus macros/)).toBeVisible();
    expect(screen.getByText(/las comidas son orientativas/)).toBeVisible();
    fireEvent.click(screen.getByRole("button", { name: "Añadir peso" }));
    expect(onOpenProfile).toHaveBeenCalledOnce();
    expect(mocks.hapticTap).toHaveBeenCalledOnce();
    expect(screen.queryByText(/kcal/)).not.toBeInTheDocument();
  });
});

describe("day summary", () => {
  const meals = [
    { name: "Desayuno", description: "Avena" },
    { name: "Cena", description: "Pescado" },
  ];

  it("fills the ring with the meals checked today and says how many are left", () => {
    render(<MealsList meals={meals} macros={null} />);

    expect(screen.getByRole("progressbar", { name: "0 de 2 comidas hechas hoy" })).toHaveAttribute("aria-valuenow", "0");
    expect(screen.getByText("Te quedan 2 comidas")).toBeVisible();

    fireEvent.click(screen.getByRole("button", { name: /Marcar Desayuno/ }));
    expect(screen.getByRole("progressbar", { name: "1 de 2 comidas hechas hoy" })).toHaveAttribute("aria-valuenow", "50");
    expect(screen.getByText("Te queda 1 comida")).toBeVisible();

    fireEvent.click(screen.getByRole("button", { name: /Marcar Cena/ }));
    expect(screen.getByRole("progressbar", { name: "2 de 2 comidas hechas hoy" })).toHaveAttribute("aria-valuenow", "100");
    expect(screen.getByText("Día completo")).toBeVisible();
  });

  it("without meals, shows each macro target with its real share of the day's energy", () => {
    render(<MealsList meals={[]} macros={{ protein: 140, carbs: 220, fats: 65 }} />);

    expect(screen.getByText("2.025")).toBeVisible();
    expect(screen.getByRole("listitem", { name: "Proteína: objetivo diario de 140 gramos, 28 % de las calorías" })).toBeVisible();
    expect(screen.getByRole("listitem", { name: "Hidratos: objetivo diario de 220 gramos, 43 % de las calorías" })).toBeVisible();
    expect(screen.getByRole("listitem", { name: "Grasas: objetivo diario de 65 gramos, 29 % de las calorías" })).toBeVisible();
  });

  it("keeps the plan's calorie target when it is set explicitly", () => {
    render(<MealsList meals={[]} macros={{ protein: 140, carbs: 220, fats: 65, calories: 2000 }} />);

    expect(screen.getByText("2.000")).toBeVisible();
    expect(screen.queryByRole("progressbar")).not.toBeInTheDocument();
    // Sin comidas que marcar: el aviso de la estimación bajo el anillo y la acción para prepararlas.
    expect(screen.getByText(/^Estimación según tus datos y objetivo\./)).toBeVisible();
    expect(screen.getByText("Tus comidas de hoy")).toBeVisible();
    expect(screen.getByRole("button", { name: "Preparar mis comidas" })).toBeVisible();
  });

  it("does not draw a summary while the plan is still being prepared", () => {
    render(<MealsList meals={[]} macros={null} />);

    expect(screen.getByText("Tu plan de comidas, en camino")).toBeVisible();
    expect(screen.queryByRole("progressbar")).not.toBeInTheDocument();
    expect(screen.queryByRole("list", { name: "Macros del día" })).not.toBeInTheDocument();
  });
});

/** Deja cada petición de foto pendiente y devuelve la lista para resolverlas a mano. */
const pendingCovers = () => {
  const pending: Array<(url: string | null) => void> = [];
  mocks.invoke.mockImplementation(() => new Promise((resolve) => {
    pending.push((url) => resolve({ data: { url }, error: null }));
  }));
  return pending;
};

const OLD_DISH = "Plato A";
const OLD_PHOTO = "https://cdn.test/plato-a.jpg";
const NEW_DISH = "Plato B";
const NEW_PHOTO = "https://cdn.test/plato-b.jpg";

/** Cuenta cada valor que devuelve el hook en cada render: así se ve el frame con la foto vieja. */
const PhotoProbe = ({ dish, seen }: { dish: string; seen: Array<string | null> }) => {
  seen.push(useMealPhoto(dish));
  return null;
};

describe("meal photos follow the current dish", () => {
  it("never paints the previous dish's photo while the new one is on its way", async () => {
    const pending = pendingCovers();
    const seen: Array<string | null> = [];
    const { rerender } = render(<PhotoProbe dish={OLD_DISH} seen={seen} />);

    await waitFor(() => expect(pending).toHaveLength(1));
    await act(async () => { pending[0](OLD_PHOTO); });
    await waitFor(() => expect(seen[seen.length - 1]).toBe(OLD_PHOTO));

    // Se regenera el plan: el primer render con el plato nuevo no puede seguir enseñando el viejo.
    seen.length = 0;
    rerender(<PhotoProbe dish={NEW_DISH} seen={seen} />);
    expect(seen).not.toContain(OLD_PHOTO);
    expect(seen.every((url) => url === null)).toBe(true);

    await waitFor(() => expect(pending).toHaveLength(2));
    await act(async () => { pending[1](NEW_PHOTO); });
    await waitFor(() => expect(seen[seen.length - 1]).toBe(NEW_PHOTO));
  });

  it("shows the new dish's cached photo straight away instead of the previous one", async () => {
    localStorage.setItem("autopilot.aiCovers.v1", JSON.stringify({ "m:plato b": NEW_PHOTO }));
    const pending = pendingCovers();
    const seen: Array<string | null> = [];
    const { rerender } = render(<PhotoProbe dish={OLD_DISH} seen={seen} />);

    await waitFor(() => expect(pending).toHaveLength(1));
    await act(async () => { pending[0](OLD_PHOTO); });
    await waitFor(() => expect(seen[seen.length - 1]).toBe(OLD_PHOTO));

    seen.length = 0;
    rerender(<PhotoProbe dish={NEW_DISH} seen={seen} />);
    expect(seen).not.toContain(OLD_PHOTO);
    expect(seen[seen.length - 1]).toBe(NEW_PHOTO);
  });
});

describe("regenerate meals", () => {
  it("asks first and then regenerates only the meals", async () => {
    const onMealsGenerated = vi.fn();
    mocks.invoke.mockImplementation((name: string) => Promise.resolve(
      name === "sync-nutrition-macros" ? { data: { updated: true, meals_updated: true }, error: null } : { data: { url: null }, error: null },
    ));
    render(<MealsList meals={[{ name: "Comida", description: "Plato" }]} onMealsGenerated={onMealsGenerated} />);
    // «Regenerar comidas» vive en el «···» de «Comidas de hoy», no a la vista.
    expect(screen.queryByRole("button", { name: "Regenerar" })).not.toBeInTheDocument();
    fireEvent.keyDown(screen.getByRole("button", { name: "Más opciones de las comidas" }), { key: "Enter" });
    fireEvent.click(await screen.findByRole("menuitem", { name: "Regenerar comidas" }));
    expect(await screen.findByText("¿Regenerar tus comidas?")).toBeVisible();
    expect(mocks.invoke).not.toHaveBeenCalledWith("sync-nutrition-macros", expect.anything());
    fireEvent.click(screen.getByRole("button", { name: "Regenerar comidas" }));
    await waitFor(() => expect(onMealsGenerated).toHaveBeenCalled());
    expect(mocks.invoke).toHaveBeenCalledWith("sync-nutrition-macros", { body: { regenerate_meals: true } });
  });
});

describe("meal rows", () => {
  it("keeps Plus meal rows clean: name, dish, kcal and macros on one quiet line, without weighed ingredients", () => {
    const { container } = render(
      <MealsList
        meals={[{
          name: "Comida",
          description: "Pollo con arroz y verduras",
          ingredients: [{ food: "Arroz integral", grams: 80 }, { food: "Pechuga de pollo", grams: 150 }],
          protein: 42,
          carbs: 55,
          fats: 14,
        }]}
        macros={{ protein: 140, carbs: 220, fats: 65 }}
      />,
    );

    // La fila abre el detalle; el check va aparte (como en la app).
    const meal = screen.getByRole("button", { name: "Ver detalle de Comida" });
    expect(meal.querySelector(".line-clamp-1")).toHaveTextContent("Pollo con arroz y verduras");
    expect(meal).toHaveTextContent("2.025 kcal");
    expect(meal).toHaveTextContent("P 140 g · H 220 g · G 65 g");
    expect(meal).toHaveTextContent("2.025 kcal: 140 g de proteína, 220 g de hidratos y 65 g de grasas");
    expect(meal).not.toHaveTextContent("Arroz integral");
    expect(meal).not.toHaveTextContent("80 g");
    expect(meal.querySelector("img")).toBeNull();
    expect(screen.getByRole("button", { name: "Marcar Comida como hecha" })).toBeInTheDocument();
  });

  it.skip("remounts the row when the dish changes so it cannot inherit the old photo", () => {
    localStorage.setItem("autopilot.aiCovers.v1", JSON.stringify({ "m:plato a": OLD_PHOTO, "m:plato b": NEW_PHOTO }));
    const { container, rerender } = render(
      <MealsList meals={[{ name: "Comida", description: OLD_DISH }]} />,
    );
    const before = container.querySelector("button img");
    expect(before).not.toBeNull();

    rerender(<MealsList meals={[{ name: "Comida", description: NEW_DISH }]} />);
    const after = container.querySelector("button img");

    expect(after).not.toBeNull();
    expect(after).not.toBe(before);
  });

  it.skip("shows no photo instead of repeating the same fallback on every meal", async () => {
    localStorage.setItem("autopilot.aiCovers.v1", JSON.stringify({ "m:plato a": OLD_PHOTO }));
    const { container } = render(
      <MealsList meals={[{ name: "Desayuno", description: OLD_DISH }, { name: "Comida", description: NEW_DISH }]} macros={{ protein: 140, carbs: 220, fats: 65 }} />,
    );
    await waitFor(() => expect(mocks.invoke).toHaveBeenCalled());
    const photos = [...container.querySelectorAll("img")].map((img) => img.getAttribute("src"));
    // Solo la foto propia del plato A; el B, sin foto. Y ninguna portada encima del resumen.
    expect(photos).toEqual([OLD_PHOTO]);
  });
});
