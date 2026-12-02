import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { HelmetProvider } from "react-helmet-async";
import { MemoryRouter, Route, Routes, useLocation } from "react-router-dom";
import { afterEach, describe, expect, it, vi } from "vitest";
import Welcome from "@/app/pages/Welcome";

vi.mock("@/shared/contexts/AuthContext", () => ({
  useAuth: () => ({ user: null, loading: false }),
}));

vi.mock("@/shared/lib/brandPhotos", () => ({
  BRAND_PHOTOS: { gym: "/gym.jpg" },
  useBrandPhotos: vi.fn(),
}));

vi.mock("@/shared/lib/native", () => ({ hapticTap: vi.fn() }));

const LocationProbe = () => {
  const location = useLocation();
  return <div data-testid="location">{location.pathname}</div>;
};

const renderWelcome = () =>
  render(
    <HelmetProvider>
      <MemoryRouter initialEntries={["/"]}>
        <Routes>
          <Route path="/" element={<Welcome />} />
          <Route path="/onboarding" element={<LocationProbe />} />
          <Route path="/login" element={<LocationProbe />} />
        </Routes>
      </MemoryRouter>
    </HelmetProvider>,
  );

afterEach(cleanup);

describe("welcome", () => {
  it("uses the centered 52px brand mark and requested headline", () => {
    renderWelcome();

    expect(screen.getByRole("heading", { name: "Entrena con precisión" })).toBeInTheDocument();
    expect(document.querySelector('svg[width="52"][height="52"]')).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Empezar" })).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Ya tengo cuenta" })).toBeInTheDocument();
  });

  it("routes the primary and secondary actions to their existing flows", () => {
    renderWelcome();
    fireEvent.click(screen.getByRole("button", { name: "Empezar" }));
    expect(screen.getByTestId("location")).toHaveTextContent("/onboarding");

    cleanup();
    renderWelcome();
    fireEvent.click(screen.getByRole("button", { name: "Ya tengo cuenta" }));
    expect(screen.getByTestId("location")).toHaveTextContent("/login");
  });
});
