import { beforeEach, expect, it, vi } from "vitest";
const rpc = vi.hoisted(() => vi.fn());
vi.mock("@/shared/integrations/supabase/client", () => ({ supabase: { rpc } }));
import { claimPendingFriend, cleanFriendCode, friendInvite, savePendingFriend } from "./friendCode";

beforeEach(() => { rpc.mockReset(); localStorage.clear(); });

it("saca el código de lo que se pegue", () => {
  expect(cleanFriendCode(" #a7k2m9qx4b ")).toBe("A7K2M9QX4B");
  expect(cleanFriendCode(friendInvite("A7K2M9QX4B"))).toBe("A7K2M9QX4B");
  expect(cleanFriendCode("https://autopilotplan.com/amigo/A7K2M9QX4B")).toBe("A7K2M9QX4B");
});

it("la invitación aceptada sin cuenta se añade una sola vez y aguanta un fallo de red", async () => {
  savePendingFriend("A7K2M9QX4B");
  rpc.mockResolvedValueOnce({ data: null, error: new Error("red") });
  expect(await claimPendingFriend()).toBe(false);
  rpc.mockResolvedValue({ data: true, error: null });
  expect(await claimPendingFriend()).toBe(true);
  expect(rpc).toHaveBeenLastCalledWith("add_friend", { p_code: "A7K2M9QX4B" });
  expect(await claimPendingFriend()).toBe(false);
  expect(rpc).toHaveBeenCalledTimes(2);
});
