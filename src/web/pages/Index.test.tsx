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
  it("shows the product page and takes its primary action to signup", async () => {
    open();
    const main = await screen.findByRole("main");
    expect(within(main).getByRole("heading", { level: 1 })).toHaveTextContent(/Entrena con plan\.\s*Progresa sin pensar\./);
    for (const name of ["Una tarde con Autopilot.", "¿Con qué entrenas?", "Las cuentas las hace Autopilot.", "Hoy toca empezar."]) expect(within(main).getByRole("heading", { name })).toBeInTheDocument();
    expect(within(main).getAllByRole("img", { name: "Pantalla Hoy de ejemplo" })).toHaveLength(1);
    fireEvent.click(within(main).getAllByRole("link", { name: /Empezar gratis/ })[0]);
    expect(screen.getByTestId("destination")).toHaveTextContent("/signup");
  });


  it("lets you tick the last set, rest and see the next load", async () => {
    open();
    const last = await screen.findByRole("checkbox", { name: /Serie 3/ });
    expect(last).not.toBeChecked();
    fireEvent.click(last);
    expect(last).toBeChecked();
    expect(screen.getByText("La próxima vez, 65 kg")).toBeInTheDocument();
    expect(screen.getByText("1:30")).toBeInTheDocument();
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
