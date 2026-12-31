import { useEffect, useRef, useState } from "react";
import { X } from "lucide-react";
import { toast } from "sonner";
import type { Profile } from "@/app/pages/Admin";
import { Button } from "@/shared/components/ui/button";
import { ListGroup, ListRow } from "@/shared/components/ui/list";
import { DEFAULT_MONEY, loadMoneyPlan, monthlyMoney, payingClients, saveMoneyPlan, type MoneyCost, type MoneyPlan } from "@/shared/lib/adminMoney";

const euro = (value: number) => `${value.toLocaleString("es-ES", { minimumFractionDigits: 2, maximumFractionDigits: 2 })} €`;

/** Cifra que se escribe en la propia fila; admite coma. */
const NumberField = ({ label, value, unit, onChange }: { label: string; value: number; unit?: string; onChange: (value: number) => void }) => {
  const [text, setText] = useState(() => String(value).replace(".", ","));
  const typed = Number(text.replace(",", ".")) || 0;
  useEffect(() => { if (typed !== value) setText(String(value).replace(".", ",")); }, [value]); // eslint-disable-line react-hooks/exhaustive-deps
  return (
    <span className="flex items-center gap-1.5">
      <input
        aria-label={label} inputMode="decimal" value={text}
        onFocus={(e) => e.target.select()}
        onChange={(e) => { const next = e.target.value.replace(/[^\d.,]/g, ""); setText(next); onChange(Number(next.replace(",", ".")) || 0); }}
        className="h-10 w-20 rounded-xl bg-secondary px-3 text-right type-body tabular-nums outline-none focus-visible:ring-2 focus-visible:ring-ring"
      />
      {unit ? <span className="w-4 type-body text-muted-foreground">{unit}</span> : null}
    </span>
  );
};

/** Admin → Dinero (`AdminMoneyView` en la app): lo que te queda al mes, con todo editable. Se guarda solo. */
const AdminMoney = ({ users }: { users: Profile[] }) => {
  const real = payingClients(users);
  const [plan, setPlan] = useState<MoneyPlan | null>(null);
  const [people, setPeople] = useState<number | null>(null);
  const timer = useRef<number>();
  const latest = useRef<MoneyPlan | null>(null);

  useEffect(() => { void loadMoneyPlan().then(setPlan, () => setPlan(DEFAULT_MONEY)); }, []);
  // Al salir de la página se guarda lo último escrito.
  useEffect(() => () => { window.clearTimeout(timer.current); if (latest.current) void saveMoneyPlan(latest.current); }, []);
  if (!plan) return null;

  const change = (next: MoneyPlan) => {
    setPlan(next);
    latest.current = next;
    window.clearTimeout(timer.current);
    timer.current = window.setTimeout(() => {
      latest.current = null;
      void saveMoneyPlan(next).then((ok) => { if (!ok) toast.error("Guardado solo en este dispositivo", { id: "admin-money" }); });
    }, 700);
  };
  const setCost = (id: string, patch: Partial<MoneyCost>) => change({ ...plan, costs: plan.costs.map((cost) => (cost.id === id ? { ...cost, ...patch } : cost)) });
  const plus = people ?? real.plus;
  const money = monthlyMoney(plan, { plus, coach: real.coach });

  return (
    <div className="mx-auto w-full max-w-3xl space-y-6">
      <section className="surface-card p-4">
        <p className="type-subhead text-muted-foreground">Te quedan al mes</p>
        <p className="type-large-title tabular-nums">{euro(money.net)}</p>
        <dl className="mt-3 space-y-2 type-subhead">
          {[["Pagan los usuarios", money.gross], ["IVA", -money.vat], ["Comisión de Apple", -money.apple], ["Tus gastos", -money.costs]].map(([label, value]) => (
            <div key={label} className="flex justify-between gap-3"><dt className="text-muted-foreground">{label}</dt><dd className="tabular-nums">{euro(Number(value) || 0)}</dd></div>
          ))}
        </dl>
      </section>

      <ListGroup header="La cuenta" footer="Cambia los usuarios para ver cuánto ganarías con más. Los días de prueba no cuentan. El precio de aquí es solo para calcular.">
        <ListRow title="Usuarios de pago" subtitle={people !== null && people !== real.plus ? `Ahora tienes ${real.plus}` : undefined} trailing={<NumberField label="Usuarios de pago" value={plus} unit=" " onChange={(v) => setPeople(Math.round(v))} />} />
        <ListRow title="Precio de Plus" trailing={<NumberField label="Precio de Plus" value={plan.plus} unit="€" onChange={(v) => change({ ...plan, plus: v })} />} />
        {real.coach > 0 && <ListRow title="Precio de Coach" subtitle={`${real.coach} de pago`} trailing={<NumberField label="Precio de Coach" value={plan.coach} unit="€" onChange={(v) => change({ ...plan, coach: v })} />} />}
        <ListRow title="IVA" trailing={<NumberField label="IVA" value={plan.vat} unit="%" onChange={(v) => change({ ...plan, vat: v })} />} />
        <ListRow title="Comisión de Apple" trailing={<NumberField label="Comisión de Apple" value={plan.fee} unit="%" onChange={(v) => change({ ...plan, fee: Math.min(v, 100) })} />} />
      </ListGroup>

      <ListGroup header="Tus gastos">
        {plan.costs.length === 0 && <ListRow title="Sin gastos" />}
        {plan.costs.map((cost) => (
          <div key={cost.id} className="flex flex-wrap items-center gap-x-2 gap-y-1 py-3 [&:not(:last-child)]:sep-b">
            <input
              aria-label="Nombre del gasto" value={cost.name} placeholder="Nombre del gasto" onChange={(e) => setCost(cost.id, { name: e.target.value })}
              className="h-10 min-w-[60%] flex-1 bg-transparent type-body outline-none placeholder:text-muted-foreground"
            />
            <button type="button" aria-label={`Quitar ${cost.name || "gasto"}`} onClick={() => change({ ...plan, costs: plan.costs.filter((c) => c.id !== cost.id) })} className="grid h-10 w-10 place-items-center text-muted-foreground"><X className="h-4 w-4" /></button>
            <div className="flex w-full items-center justify-between gap-2">
              <button type="button" aria-label="Cambiar entre al mes y al año" onClick={() => setCost(cost.id, { every: cost.every === "year" ? "month" : "year" })} className="h-10 rounded-xl bg-secondary px-3 type-subhead">{cost.every === "year" ? "Al año" : "Al mes"}</button>
              <NumberField label={`Importe de ${cost.name || "gasto"}`} value={cost.amount} unit="€" onChange={(v) => setCost(cost.id, { amount: v })} />
            </div>
          </div>
        ))}
      </ListGroup>
      <Button variant="tinted" className="w-full" onClick={() => change({ ...plan, costs: [...plan.costs, { id: crypto.randomUUID(), name: "", amount: 0, every: "month" }] })}>Añadir gasto</Button>
    </div>
  );
};

export default AdminMoney;
