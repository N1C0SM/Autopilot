import { expect, it } from "vitest";
import { freeScanAt, nextFreeScan } from "../../../supabase/functions/_shared/scan-limit";
import { scanLimitTitle } from "@/shared/lib/scanLimit";

const now = Date.parse("2027-01-01T12:00:00Z");
it("un escáner gratis cada cuatro semanas", () => {
  expect(nextFreeScan([], now)).toBeNull();
  expect(nextFreeScan([null, undefined, "no es fecha"], now)).toBeNull();
  expect(nextFreeScan(["2026-12-31T12:00:00Z"], now)).toBe("2027-01-28T12:00:00.000Z");
  expect(nextFreeScan(["2026-12-04T12:00:00Z"], now)).toBeNull();
  // Manda el último, y una fecha del futuro no alarga la espera.
  expect(nextFreeScan(["2026-10-01T12:00:00Z", "2026-12-20T12:00:00Z"], now)).toBe("2027-01-17T12:00:00.000Z");
  expect(nextFreeScan(["2030-01-01T00:00:00Z"], now)).toBe("2027-01-29T12:00:00.000Z");
  expect(scanLimitTitle(new Date(2027, 0, 29))).toBe("Tu próximo escáner, el 29 de enero");
});
it("borrar el análisis no lo adelanta y una estimación sin foto no cuenta", async () => {
  const db = (rows: Record<string, unknown[] | null>) => ({ from: (table: string) => {
    const query = { select: () => query, eq: () => query, order: () => query, limit: () => Promise.resolve({ data: rows[table] }) };
    return query;
  } });
  const today = new Date().toISOString();
  expect(await freeScanAt(db({ rate_limits: [{ created_at: today }], scan_history: [] }), "u")).not.toBeNull();
  expect(await freeScanAt(db({ rate_limits: [], scan_history: [{ taken_at: today, estimated: null }] }), "u")).not.toBeNull();
  expect(await freeScanAt(db({ rate_limits: [], scan_history: [{ taken_at: today, estimated: "true" }] }), "u")).toBeNull();
  expect(await freeScanAt(db({ rate_limits: null, scan_history: null }), "u")).toBeNull();
});
