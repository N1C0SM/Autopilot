import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { HelmetProvider } from "react-helmet-async";
import { MemoryRouter, Route, Routes, useLocation } from "react-router-dom";
import { afterEach, describe, expect, it, vi } from "vitest";
import OnboardingChoice from "@/app/pages/OnboardingChoice";

vi.mock("@/shared/lib/brandPhotos", () => ({
  BRAND_PHOTOS: { dumbbells: "/dumbbells.jpg", gym: "/gym.jpg" },
  useBrandPhotos: vi.fn(),
}));

vi.mock("@/shared/lib/analytics", () => ({ track: vi.fn() }));
vi.mock("@/shared/lib/native", () => ({ hapticTap: vi.fn() }));

const LocationProbe = () => {
  const location = useLocation();
  return <div data-testid="location">{location.pathname}</div>;
};

const renderChoice = () =>
  render(
    <HelmetProvider>
      <MemoryRouter initialEntries={["/onboarding-choice"]}>
        <Routes>
          <Route path="/onboarding-choice" element={<OnboardingChoice />} />
          <Route path="/onboarding" element={<LocationProbe />} />
          <Route path="/scan" element={<LocationProbe />} />
        </Routes>
      </MemoryRouter>
    </HelmetProvider>,
  );

afterEach(cleanup);

describe("onboarding choice", () => {
  it("asks a direct question and keeps both existing setup routes", () => {
    renderChoice();

    expect(screen.getByRole("heading", { name: "¿Cómo prefieres empezar?" })).toBeInTheDocument();
    fireEvent.click(screen.getByRole("button", { name: /Responder preguntas/ }));
    expect(screen.getByTestId("location")).toHaveTextContent("/onboarding");

    cleanup();
    renderChoice();
    fireEvent.click(screen.getByRole("button", { name: /Escanear mi físico/ }));
    expect(screen.getByTestId("location")).toHaveTextContent("/scan");
  });
});
