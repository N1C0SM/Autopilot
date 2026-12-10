import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { cleanup, fireEvent, render, screen, within } from "@testing-library/react";
import { MemoryRouter, Route, Routes, useLocation } from "react-router-dom";
import { HelmetProvider } from "react-helmet-async";
import Index from "@/web/pages/Index";

vi.mock("@/shared/lib/analytics", () => ({ track: vi.fn() }));
vi.mock("@/shared/lib/freeCampaign", () => ({ useFreeCampaign: () => false }));
vi.mock("@/shared/lib/planCatalog", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@/shared/lib/planCatalog")>();
  const plans = actual.fallbackCatalog();
  return { ...actual, usePlanCatalog: () => plans, usePlanAvailability: () => actual.availabilityFrom(plans) };
});
vi.mock("@/shared/lib/native", () => ({ hapticTap: vi.fn(), isNative: vi.fn().mockReturnValue(false) }));
vi.mock("@/shared/integrations/supabase/client", () => ({
  supabase: {
    rpc: vi.fn().mockResolvedValue({ data: [{ show_app_download: false }], error: null }),
  },
}));
function Destination() {
  const location = useLocation();
  return <p data-testid="destination">{location.pathname}{location.search}{location.hash}</p>;
}
function open(path = "/") {
  return render(<HelmetProvider><MemoryRouter initialEntries={[path]}><Routes>
    <Route path="/" element={<Index />} /><Route path="*" element={<Destination />} />
  </Routes></MemoryRouter></HelmetProvider>);
}
beforeEach(() => { vi.stubGlobal("IntersectionObserver", class { observe() {} unobserve() {} disconnect() {} takeRecords() { return []; } }); vi.spyOn(window, "scrollTo").mockImplementation(() => {}); });
afterEach(() => { cleanup(); vi.restoreAllMocks(); vi.unstubAllGlobals(); });

describe("short public home", () => {
  it("shows the product-first landing and takes its primary action to signup", async () => {
    open();
    const main = await screen.findByRole("main");
    expect(within(main).getByRole("heading", { level: 1 })).toHaveTextContent(/Gimnasio y\s*calistenia\./);
    expect(within(main).getByRole("heading", { name: /Cada serie, con sus datos/ })).toBeInTheDocument();
    expect(within(main).getByRole("heading", { name: /Una rutina. Barra, anillas y lastre/ })).toBeInTheDocument();
    expect(within(main).getByRole("heading", { name: /No solo registres. Decide la carga/ })).toBeInTheDocument();
    expect(within(main).getAllByText("Hola, Álex")).toHaveLength(1);
    expect(within(main).getAllByRole("group", { name: "Secciones de la demo" })).toHaveLength(2);
    const startButtons = within(main).getAllByRole("button", { name: "Empezar Cuerpo completo" });
    expect(startButtons).toHaveLength(1);
    fireEvent.click(startButtons[0]);
    expect(within(main).getByRole("button", { name: "Volver a Hoy" })).toBeInTheDocument();
    expect(within(main).getByRole("heading", { name: "Sentadilla goblet" })).toBeInTheDocument();
    expect(within(main).getAllByText("01:45")).toHaveLength(1);
    const progression = within(main).getByRole("region", { name: "Descanso y sugerencia de progresión" });
    fireEvent.click(within(progression).getByRole("button", { name: "+1 rep" }));
    expect(within(progression).getByText("36 kg × 9")).toBeInTheDocument();
    fireEvent.click(within(main).getAllByRole("link", { name: /Crear mi rutina/ })[0]);
    expect(screen.getByTestId("destination")).toHaveTextContent("/signup");
  });

  it("shows anatomy examples and a four-row Hevy comparison", async () => {
    open();
    const main = await screen.findByRole("main");
    const routine = within(main).getByRole("group", { name: "Ejemplo de rutina híbrida" });
    expect(within(routine).getAllByText("Calistenia")).toHaveLength(2);
    expect(within(routine).getByText("Gimnasio")).toBeInTheDocument();
    expect(within(main).getByRole("heading", { name: "Biomecánica sin dudas" })).toBeInTheDocument();
    expect(within(main).getByRole("heading", { name: "Dominadas lastradas" })).toBeInTheDocument();
    expect(within(main).getByRole("heading", { name: "Press militar" })).toBeInTheDocument();

    const comparisonRegion = within(main).getByRole("region", { name: "Comparativa desplazable entre Hevy y Autopilot" });
    expect(comparisonRegion).toHaveAttribute("tabindex", "0");
    const comparison = within(comparisonRegion).getByRole("table", { name: "Comparativa entre Hevy y Autopilot" });
    expect(within(comparison).getAllByRole("row")).toHaveLength(5);
    for (const text of [
      "Carga y progresión",
      "Disciplinas",
      "Nutrición",
      "Enfoque",
      "Libreta en blanco que tienes que rellenar tú",
      "Calcula qué peso levantar hoy para no estancarte",
      "Diseñado solo para pesas y máquinas tradicionales",
      "Híbrido real: básicos con lastre, anillas y barra en la misma rutina",
      "Cero (tienes que usar otra app aparte)",
      "Calorías y macros integrados y ajustados a tu gasto",
      "Feed social y distracciones",
      "Sin ruido: entras, registras y progresas",
    ]) {
      expect(within(comparison).getByText(text)).toBeInTheDocument();
    }
  });

  it("shows only the public Free and Plus prices", async () => {
    open();
    const main = await screen.findByRole("main");
    expect(within(main).getByText("0", { selector: "span" })).toBeInTheDocument();
    expect(within(main).getByText("14,99")).toBeInTheDocument();
    expect(within(main).getByText(/7 días de prueba/)).toBeInTheDocument();
    expect(within(main).queryByText("Coach")).not.toBeInTheDocument();
  });

  it("opens mobile navigation and reaches the questions page", async () => {
    open();
    fireEvent.click(await screen.findByRole("button", { name: "Abrir menú" }));
    const menu = screen.getByRole("navigation", { name: "Menú móvil" });
    fireEvent.click(within(menu).getByRole("link", { name: "Soporte" }));
    expect(screen.getByTestId("destination")).toHaveTextContent("/preguntas-frecuentes");
  });

  it.each([
    ["/#pricing", "/planes"], ["/?utm_source=example#ver-app", "/como-funciona?utm_source=example#demo"],
    ["/#equipo", "/equipo"], ["/#como-funciona", "/como-funciona"],
  ])("preserves old section links: %s", (from, expected) => {
    open(from);
    expect(screen.getByTestId("destination").textContent).toBe(expected);
  });
});
