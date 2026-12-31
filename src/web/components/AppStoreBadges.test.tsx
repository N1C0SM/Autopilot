import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import AppStoreBadges from "@/web/components/AppStoreBadges";
import { appStoreId, linksForDevice, storeLinks } from "@/shared/lib/storeLinks";

const rpc = vi.fn();
let iosNative = false;
vi.mock("@/shared/integrations/supabase/client", () => ({ supabase: { rpc: (...args: unknown[]) => rpc(...args) } }));
vi.mock("@/shared/lib/platform", () => ({ isIOSNative: () => iosNative }));
vi.mock("@/shared/lib/native", () => ({ hapticTap: vi.fn(), isNative: vi.fn().mockReturnValue(false) }));
vi.mock("@/shared/lib/analytics", () => ({ track: vi.fn() }));

const ios = "https://apps.apple.com/es/app/autopilot/id1234567890", android = "https://play.google.com/store/apps/details?id=app.autopilotplan";
const answer = (row: object) => rpc.mockResolvedValue({ data: [row], error: null });
beforeEach(() => { rpc.mockReset(); iosNative = false; localStorage.clear(); });
afterEach(cleanup);

describe("botones de las tiendas", () => {
  it("dentro de la app del iPhone no hay nada que descargar", () => {
    iosNative = true;
    expect(render(<AppStoreBadges source="t" />).container).toBeEmptyDOMElement();
    expect(rpc).not.toHaveBeenCalled();
  });

  it("encendidos y con enlace, salen los dos", async () => {
    answer({ show_app_download: true, app_store_url: ios, play_store_url: android });
    render(<AppStoreBadges source="t" />);
    expect(await screen.findByRole("link", { name: "Descargar en la App Store" })).toHaveAttribute("href", ios);
    expect(screen.getByRole("link", { name: "Disponible en Google Play" })).toHaveAttribute("href", android);
  });

  it("al apagarlos en Admin desaparecen, aunque se hubieran visto antes", async () => {
    localStorage.setItem("store-links", JSON.stringify({ ios, android }));
    answer({ show_app_download: false, app_store_url: ios, play_store_url: android });
    const { container } = render(<AppStoreBadges source="t" />);
    expect(screen.getAllByRole("link")).toHaveLength(2);
    await vi.waitFor(() => expect(container).toBeEmptyDOMElement());
  });

  it("sin enlace no hay botón, y cada móvil ve su tienda", () => {
    expect(storeLinks({ show_app_download: true, app_store_url: "", play_store_url: android })).toEqual({ ios: "", android });
    expect(storeLinks({ app_store_url: "javascript:alert(1)" }).ios).toBe("");
    expect(linksForDevice({ ios, android }, "Mozilla/5.0 (iPhone; CPU iPhone OS 27_4)")).toEqual({ ios, android: "" });
    expect(linksForDevice({ ios, android }, "Mozilla/5.0 (Linux; Android 16)")).toEqual({ ios: "", android });
    expect(appStoreId(ios)).toBe("1234567890");
    expect(appStoreId("https://apps.apple.com/es/")).toBeNull();
  });
});
