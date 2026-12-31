import { expect, it } from "vitest";
import { lastWeekLine, periodLeft, rankBy, type RankRow } from "@/shared/lib/friendRanking";

const names: Record<string, string> = { a: "Ana Ruiz", b: "Luis", n: "Nico" }, nameOf = (id: string) => names[id];
const row = (user_id: string, last_week: number, week = 0, month = 0, total = 0): RankRow => ({ user_id, is_me: user_id === "n", last_week, week, month, total });

it("dice quién ganó la semana pasada", () => {
  expect(lastWeekLine([row("a", 4), row("n", 2)], nameOf)).toBe("La semana pasada ganó Ana, con 4 días.");
  expect(lastWeekLine([row("a", 1), row("n", 2)], nameOf)).toBe("La semana pasada ganaste tú, con 2 días.");
  expect(lastWeekLine([row("a", 3), row("n", 3)], nameOf)).toBe("La semana pasada empatasteis tú y Ana, con 3 días.");
  expect(lastWeekLine([row("b", 3), row("a", 3), row("n", 1)], nameOf)).toBe("La semana pasada empataron Ana y Luis, con 3 días.");
  expect(lastWeekLine([row("a", 0), row("n", 0)], nameOf)).toBe("");
});
it("cada periodo ordena por lo suyo y dice lo que queda", () => {
  const rows = [row("a", 0, 1, 9, 10), row("n", 0, 3, 5, 40)];
  expect(rankBy(rows, "week", nameOf)[0].user_id).toBe("n");
  expect(rankBy(rows, "month", nameOf)[0].user_id).toBe("a");
  expect(periodLeft("month", new Date(2026, 11, 31))).toBe("Acaba hoy");
  expect(periodLeft("month", new Date(2026, 11, 30))).toBe("Quedan 2 días");
  expect(periodLeft("total")).toBe("");
});
