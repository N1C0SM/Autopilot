import { fireEvent, render, renderHook, screen, waitFor } from "@testing-library/react";
import { beforeEach, expect, it, vi } from "vitest";
import type { DayPlan } from "@/shared/types/training";

const mocks = vi.hoisted(() => ({ friends: [] as unknown[], groups: [] as unknown[] }));
vi.mock("@/shared/integrations/supabase/client", () => ({ supabase: { rpc: (fn: string) => Promise.resolve({ error: null, data: fn === "my_username" ? "nico" : fn === "get_friends" ? mocks.friends : fn === "create_routine_link" ? "abc123" : null }) } }));
vi.mock("@/shared/lib/friendGroups", () => ({ loadGroups: () => Promise.resolve(mocks.groups) }));
vi.mock("@/shared/lib/myRoutines", () => ({ myRoutines: () => Promise.resolve([{ id: "r", name: "Full Body", sessions: [{ day: "Lunes" }] }]) }));
vi.mock("@/app/components/habit/Friends", () => ({ useFriends: () => ({ username: "nico", friends: [] }), AddFriendCard: () => <p>Añadir</p> }));
vi.mock("@/shared/lib/native", () => ({ hapticTap: vi.fn(), hapticNotify: vi.fn() }));
import TrainTogether, { useTrainTogether } from "./TrainTogether";

const day = { day: "Lunes", type: "gimnasio", exercises: [{ name: "Remo" }] } as unknown as DayPlan;
beforeEach(() => { localStorage.clear(); mocks.friends = []; mocks.groups = []; });

it("sin amigos ni grupos, manda la rutina entera y cómo encontrarte; solo una vez", async () => {
  const { result } = renderHook(() => useTrainTogether(true, "u", { ...day }));
  await waitFor(() => expect(result.current?.name).toBe("Full Body"));
  expect(result.current?.text).toBe("Te paso mi rutina «Full Body» de Autopilot: https://autopilotplan.com/rutina/abc123 Añádeme en Amigos: soy @nico.");
  const done = vi.fn();
  render(<TrainTogether userId="u" invite={result.current!} onDone={done} />);
  fireEvent.click(screen.getByRole("button", { name: "Ahora no" }));
  expect(done).toHaveBeenCalledOnce();
  const again = renderHook(() => useTrainTogether(true, "u", day));
  await new Promise((r) => setTimeout(r, 20));
  expect(again.result.current).toBeNull();
});

it.each([["amigos", "friends"], ["grupos", "groups"]] as const)("con %s no sale", async (_name, key) => {
  mocks[key] = [{}];
  const { result } = renderHook(() => useTrainTogether(true, "u", day));
  await new Promise((r) => setTimeout(r, 20));
  expect(result.current).toBeNull();
});
