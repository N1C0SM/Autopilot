import { createRef } from "react";
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import AdminMobileHeader from "@/app/components/admin/AdminMobileHeader";

vi.mock("@/shared/lib/native", () => ({ hapticTap: vi.fn(), isNative: vi.fn().mockReturnValue(false) }));

afterEach(cleanup);

const renderHeader = (props: Partial<Parameters<typeof AdminMobileHeader>[0]> = {}) =>
  render(
    <AdminMobileHeader
      title="Hoy"
      onAccount={vi.fn()}
      name="Nico"
      contentRef={createRef<HTMLElement>()}
      layoutKey="dashboard:"
      {...props}
    />,
  );

describe("admin mobile header", () => {
  it("shows a back button to the users list only when a detail is open", () => {
    const onBack = vi.fn();
    renderHeader({ title: "Ana", onBack, backLabel: "Usuarios" });

    fireEvent.click(screen.getByRole("button", { name: "Usuarios" }));
    expect(onBack).toHaveBeenCalledTimes(1);
    expect(screen.getByText("Ana")).toBeInTheDocument();
  });

  it("on a tab there is no back button and your photo opens your account", () => {
    const onAccount = vi.fn();
    renderHeader({ onAccount });
    expect(screen.queryByRole("button", { name: "Atrás" })).not.toBeInTheDocument();
    fireEvent.click(screen.getByRole("button", { name: "Mi cuenta" }));
    expect(onAccount).toHaveBeenCalledTimes(1);
  });
});
