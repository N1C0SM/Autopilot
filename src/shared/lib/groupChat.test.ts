import { readFileSync } from "node:fs";
import { expect, it } from "vitest";
import { CHAT_COPY, chatDay, lastLine, mergeChat, QUICK_REPLIES, unreadLine, workoutLine, type GroupChatInfo, type GroupMessage } from "@/shared/lib/groupChat";

const m = (id: string, minute: number, extra: Partial<GroupMessage> = {}): GroupMessage => ({ id, user_id: "u", name: "Ana", kind: "text", body: id, at: `2027-01-01T10:${String(minute).padStart(2, "0")}:00+00:00`, is_me: false, cheers: 0, cheered: false, ...extra });
const info = (extra: Partial<GroupChatInfo>): GroupChatInfo => ({ group_id: "g", name: "Gym", photo_url: null, unread: 0, last_name: null, last_kind: null, last_body: null, last_at: null, muted: false, ...extra });

it("lo nuevo manda: se guarda lo anterior y lo que sale, y lo borrado desaparece", () => {
  const old = [m("a", 1), m("b", 5), m("borrado", 6), m("mio", 7, { state: "sending" }), m("llega", 8, { state: "sending" })];
  expect(mergeChat(old, [m("b", 5), m("c", 7), m("llega", 8)]).map((x) => x.id)).toEqual(["a", "b", "c", "llega", "mio"]);
  expect(mergeChat(old, []).map((x) => x.id)).toEqual(["mio", "llega"]);
});
it("lo que se lee en la fila y en el chat", () => {
  expect(workoutLine({ name: "Ana", is_me: false, body: "Push" })).toBe("Ana ha entrenado Push");
  expect(workoutLine({ name: "Nico", is_me: true, body: "" })).toBe("Has entrenado");
  expect(lastLine(info({}))).toBe("");
  expect(lastLine(info({ last_kind: "text", last_name: "Tú", last_body: "voy" }))).toBe("Tú: voy");
  expect(lastLine(info({ last_kind: "workout", last_name: "Tú", last_body: "Push" }))).toBe("Has entrenado Push");
  expect(unreadLine([info({ unread: 1 }), info({})])).toMatchObject({ count: 1, title: "Gym", text: "1 mensaje nuevo" });
  expect(unreadLine([info({ unread: 1 }), info({ unread: 2 })])).toMatchObject({ title: "Tus grupos", text: "3 mensajes nuevos" });
  expect([chatDay("2027-01-01T09:00:00"), chatDay("2026-12-31T23:59:00"), chatDay("2026-12-12T09:00:00")].length).toBe(3);
  expect(chatDay("2026-12-31T23:59:00", new Date("2027-01-01T00:10:00"))).toBe("Ayer");
});
it("los mismos textos que la app", () => {
  const app = readFileSync("native/Autopilot/Features/Home/HabitViews.swift", "utf8");
  for (const text of [...Object.values(CHAT_COPY), ...QUICK_REPLIES]) expect(app, text).toContain(`"${text}"`);
});
