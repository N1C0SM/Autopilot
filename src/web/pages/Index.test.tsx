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
vi.mock("@/shared/lib/native", () => ({
  hapticTap: vi.fn(),
  hapticSelection: vi.fn(),
  isNative: vi.fn().mockReturnValue(false),
}));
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
    expect(within(main).getByRole("heading", { level: 1 })).toHaveTextContent(/El tracker de entrenamiento híbrido/);
    expect(within(main).getByRole("heading", { name: /Cada serie, con sus datos/ })).toBeInTheDocument();
    expect(within(main).getByRole("heading", { name: /Una rutina. Barra, anillas y lastre/ })).toBeInTheDocument();
    expect(within(main).getByRole("heading", { name: /No solo registres. Decide la carga/ })).toBeInTheDocument();
    expect(within(main).getByRole("img", { name: "Pantalla de Autopilot con el entrenamiento del día" })).toBeInTheDocument();
    expect(within(main).getAllByText("La constancia crea el cambio.").length).toBeGreaterThan(0);
    expect(await within(main).findByRole("tablist", { name: "Pantallas de la demo" })).toBeInTheDocument();
    expect(within(main).getByText(/Muestra interactiva con datos de ejemplo/)).toBeInTheDocument();
    const progression = within(main).getByRole("region", { name: "Descanso y sugerencia de progresión" });
    fireEvent.click(within(progression).getByRole("button", { name: "+1 rep" }));
    expect(within(progression).getByText("36 kg × 9")).toBeInTheDocument();
    fireEvent.click(within(main).getAllByRole("link", { name: /Empezar gratis/ })[0]);
    expect(screen.getByTestId("destination")).toHaveTextContent("/onboarding");
  });

  it("shows a read-only weekly Today preview and navigable product tabs", async () => {
    open();
    const main = await screen.findByRole("main");
    expect(within(main).getAllByText("Tu plan").length).toBeGreaterThan(0);
    expect(within(main).getAllByText("Esta semana").length).toBeGreaterThan(0);
    expect(await within(main).findByRole("tab", { name: "Hoy" })).toHaveAttribute("aria-selected", "true");
    fireEvent.click(within(main).getByRole("tab", { name: "Entrenar" }));
    expect(within(main).getByRole("heading", { name: "Cuerpo completo" })).toBeInTheDocument();
    fireEvent.click(within(main).getByRole("tab", { name: "Nutrición" }));
    expect(within(main).getByRole("heading", { name: "Nutrición" })).toBeInTheDocument();
    fireEvent.click(within(main).getByRole("tab", { name: "Progreso" }));
    expect(within(main).getByRole("heading", { name: "Progreso" })).toBeInTheDocument();
    expect(within(main).queryByRole("tab", { name: "Chat" })).not.toBeInTheDocument();
  });

  it("shows anatomy examples and a four-row manual-recording comparison", async () => {
    open();
    const main = await screen.findByRole("main");
    const routine = within(main).getByRole("group", { name: "Ejemplo de rutina híbrida" });
    expect(within(routine).getAllByText("Calistenia")).toHaveLength(2);
    expect(within(routine).getByText("Gimnasio")).toBeInTheDocument();
    expect(within(main).getByRole("heading", { name: "Biomecánica sin dudas" })).toBeInTheDocument();
    expect(within(main).getByRole("heading", { name: "Dominadas lastradas" })).toBeInTheDocument();
    expect(within(main).getByRole("heading", { name: "Press militar" })).toBeInTheDocument();
    expect(within(main).getByRole("img", { name: /Espalda \(Vista trasera\)/ })).toBeInTheDocument();
    expect(within(main).getByRole("img", { name: /Hombros \(Vista frontal\)/ })).toBeInTheDocument();

    const comparisonRegion = within(main).getByRole("region", { name: "Registro manual y Autopilot" });
    expect(comparisonRegion).toHaveAttribute("tabindex", "0");
    const comparison = within(comparisonRegion).getByRole("table", { name: "Registro manual frente a Autopilot" });
    expect(within(comparison).getAllByRole("row")).toHaveLength(5);
    for (const text of [
      "Registro",
      "Disciplinas",
      "Siguiente sesión",
      "Nutrición",
      "Anotas peso y repeticiones por tu cuenta",
      "Guarda las series y el historial de cada sesión",
      "Organizas por separado pesas y calistenia",
      "Combina pesas y calistenia en una misma rutina",
      "Revisas lo anterior y decides qué ajustar",
      "Plus sugiere una carga o repetición a partir de tus registros.",
      "Consulta una estimación de calorías y macros para tu objetivo",
    ]) {
      expect(within(comparison).getByText(text)).toBeInTheDocument();
    }
  });

  it("shows the current public Free, Plus, and Coach prices", async () => {
    open();
    const main = await screen.findByRole("main");
    expect(within(main).getByText("Gratis")).toBeInTheDocument();
    expect(within(main).getByText("14,99")).toBeInTheDocument();
    expect(within(main).getByText("49")).toBeInTheDocument();
    expect(within(main).getAllByText(/7 días de prueba/).length).toBeGreaterThan(0);
    expect(within(main).getAllByText("Coach").length).toBeGreaterThan(0);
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
