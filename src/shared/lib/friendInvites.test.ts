import { beforeEach, expect, it, vi } from "vitest";
const rpc = vi.hoisted(() => vi.fn());
vi.mock("@/shared/integrations/supabase/client", () => ({ supabase: { rpc } }));
import { addFriend, claimPendingFriend, cleanUsername, linkCode, savePendingFriend, saveUsername, validUsername } from "./friendInvites";

beforeEach(() => { rpc.mockReset(); localStorage.clear(); });

it("distingue un nombre de usuario de un enlace pegado", async () => {
  expect(cleanUsername(" @Nicolás San ")).toBe("nicolassan");
  expect(linkCode("@nico")).toBeNull();
  expect(linkCode("Entrena conmigo: https://autopilotplan.com/amigo/A7K2M9QX4B")).toBe("A7K2M9QX4B");
  rpc.mockResolvedValue({ data: "sent", error: null });
  expect(await addFriend("@Nico")).toBe("sent");
  expect(rpc).toHaveBeenLastCalledWith("request_friend", { p_username: "nico" });
  rpc.mockResolvedValue({ data: true, error: null });
  expect(await addFriend("Entrena conmigo: https://autopilotplan.com/amigo/A7K2M9QX4B")).toBe("added");
  expect(rpc).toHaveBeenLastCalledWith("add_friend", { p_code: "A7K2M9QX4B" });
});

it("un nombre que no vale ni se envía", async () => {
  expect([validUsername("ab"), validUsername("nico_99"), validUsername(".nico")]).toEqual([false, true, false]);
  expect(await saveUsername("ab")).toBe("invalid");
  expect(rpc).not.toHaveBeenCalled();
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
