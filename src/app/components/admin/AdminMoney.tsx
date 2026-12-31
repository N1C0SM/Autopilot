import { useEffect, useRef, useState } from "react";
import { Check, X } from "lucide-react";
import { toast } from "sonner";
import type { Profile } from "@/app/pages/Admin";
import { Button } from "@/shared/components/ui/button";
import { ListGroup, ListRow } from "@/shared/components/ui/list";
import { breakEven, DEFAULT_MONEY, loadMoneyPlan, MONEY_STEPS, monthlyMoney, payingClients, perUser, saveMoneyPlan, type MoneyCost, type MoneyGoal, type MoneyPlan } from "@/shared/lib/adminMoney";

const euro = (value: number) => `${value.toLocaleString("es-ES", { useGrouping: "always" as never, minimumFractionDigits: 2, maximumFractionDigits: 2 })} €`;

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
  const [editing, setEditing] = useState(false);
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
  const setGoal = (id: string, patch: Partial<MoneyGoal>) => change({ ...plan, goals: plan.goals.map((goal) => (goal.id === id ? { ...goal, ...patch } : goal)) });
  const enough = breakEven(plan);
  const netWith = (users: number) => monthlyMoney(plan, { plus: users, coach: real.coach }).net;
  const plus = people ?? real.plus;
  const money = monthlyMoney(plan, { plus, coach: real.coach });

  return (
    <div className="mx-auto w-full max-w-3xl flex flex-col gap-6 lg:grid lg:max-w-none lg:grid-cols-2 lg:items-start">
      {/* En PC, las cuentas a la izquierda y las metas al lado. */}
      <div className="contents lg:flex lg:flex-col lg:gap-6">
      <section className="surface-card p-4">
        <p className="type-subhead text-muted-foreground">Te quedan al mes</p>
        <p className="type-large-title tabular-nums">{euro(money.net)}</p>
        <dl className="mt-3 space-y-2 type-subhead">
          {[["Pagan los usuarios", money.gross], ["IVA", -money.vat], ["Comisión de Apple", -money.apple], ["Tus gastos", -money.costs]].map(([label, value]) => (
            <div key={label} className="flex justify-between gap-3"><dt className="text-muted-foreground">{label}</dt><dd className="tabular-nums">{euro(Number(value) || 0)}</dd></div>
          ))}
          <div className="flex justify-between gap-3 border-t border-border/60 pt-2"><dt className="text-muted-foreground">Te deja cada usuario</dt><dd className="tabular-nums">{euro(perUser(plan))}</dd></div>
          {enough !== null && <div className="flex justify-between gap-3"><dt className="text-muted-foreground">Cubres los gastos con</dt><dd className="tabular-nums">{enough} {enough === 1 ? "usuario" : "usuarios"}</dd></div>}
        </dl>
      </section>

      <ListGroup className="order-3 lg:order-none" header="La cuenta" footer="Cambia los usuarios para ver cuánto ganarías con más. Los días de prueba no cuentan. El precio de aquí es solo para calcular.">
        <ListRow title="Usuarios de pago" subtitle={people !== null && people !== real.plus ? `Ahora tienes ${real.plus}` : undefined} trailing={<NumberField label="Usuarios de pago" value={plus} unit=" " onChange={(v) => setPeople(Math.round(v))} />} />
        <ListRow title="Precio de Plus" trailing={<NumberField label="Precio de Plus" value={plan.plus} unit="€" onChange={(v) => change({ ...plan, plus: v })} />} />
        {real.coach > 0 && <ListRow title="Precio de Coach" subtitle={`${real.coach} de pago`} trailing={<NumberField label="Precio de Coach" value={plan.coach} unit="€" onChange={(v) => change({ ...plan, coach: v })} />} />}
        <ListRow title="IVA" trailing={<NumberField label="IVA" value={plan.vat} unit="%" onChange={(v) => change({ ...plan, vat: v })} />} />
        <ListRow title="Comisión de Apple" trailing={<NumberField label="Comisión de Apple" value={plan.fee} unit="%" onChange={(v) => change({ ...plan, fee: Math.min(v, 100) })} />} />
      </ListGroup>

      <div className="order-4 space-y-3 lg:order-none">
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
      </div>

      <div className="contents lg:flex lg:flex-col lg:gap-6">
      <section aria-labelledby="money-goals" className="order-2 lg:order-none">
        <div className="flex items-center justify-between px-4 pb-1">
          <h2 id="money-goals" className="type-subhead font-semibold text-muted-foreground">Tus metas</h2>
          <button type="button" onClick={() => setEditing(!editing)} className="min-h-11 type-subhead font-semibold transition-opacity active:opacity-60">{editing ? "Listo" : "Editar"}</button>
        </div>
        <ul className="surface-card px-4">
          {plan.goals.length === 0 && <li className="flex min-h-[52px] items-center type-body text-muted-foreground">Sin metas</li>}
          {(editing ? plan.goals : [...plan.goals].sort((a, b) => a.users - b.users)).map((goal) => editing ? (
            <li key={goal.id} className="flex items-center gap-2 py-2 [&:not(:last-child)]:sep-b">
              <input aria-label="Nombre de la meta" value={goal.name} placeholder="Nombre de la meta" onChange={(e) => setGoal(goal.id, { name: e.target.value })}
                className="h-11 min-w-0 flex-1 bg-transparent type-body outline-none placeholder:text-muted-foreground" />
              <NumberField label={`Usuarios de ${goal.name || "la meta"}`} value={goal.users} onChange={(v) => setGoal(goal.id, { users: Math.round(v) })} />
              <button type="button" aria-label={`Quitar ${goal.name || "meta"}`} onClick={() => change({ ...plan, goals: plan.goals.filter((g) => g.id !== goal.id) })} className="-mr-2 grid h-11 w-11 shrink-0 place-items-center text-muted-foreground"><X className="h-4 w-4" /></button>
            </li>
          ) : (() => {
            const done = real.plus >= goal.users;
            return (
              <li key={goal.id} className="py-3.5 [&:not(:last-child)]:sep-b">
                <div className="flex items-center gap-3">
                  <div className="min-w-0 flex-1">
                    <p className="truncate type-headline">{goal.name || "Meta"}</p>
                    <p className="type-subhead tabular-nums text-muted-foreground">{euro(netWith(goal.users))} al mes</p>
                  </div>
                  {done
                    ? <span className="grid h-7 w-7 place-items-center rounded-lg bg-[hsl(var(--brand))] text-background"><Check className="h-4 w-4" strokeWidth={3} aria-label="Conseguida" /></span>
                    : <span className="type-subhead tabular-nums text-muted-foreground">{real.plus} de {goal.users}</span>}
                </div>
                <div aria-hidden="true" className="mt-2.5 h-1.5 overflow-hidden rounded-full bg-secondary"><div className="h-full rounded-full bg-[hsl(var(--brand))] transition-[width] duration-500" style={{ width: `${goal.users > 0 ? Math.min(100, (real.plus / goal.users) * 100) : 100}%` }} /></div>
              </li>
            );
          })())}
        </ul>
        {editing && <Button variant="tinted" className="mt-3 w-full" onClick={() => change({ ...plan, goals: [...plan.goals, { id: crypto.randomUUID(), name: "", users: 0 }] })}>Añadir meta</Button>}
      </section>

      <section aria-labelledby="money-steps" className="order-2 lg:order-none">
        <h2 id="money-steps" className="px-4 pb-2 type-subhead font-semibold text-muted-foreground">Cuánto te quedaría</h2>
        <dl className="surface-card grid grid-cols-2 gap-x-8 px-4 py-2 sm:grid-cols-4">
          {MONEY_STEPS.map((users) => (
            <div key={users} className="py-2.5"><dt className="type-footnote text-muted-foreground">{users} {users === 1 ? "usuario" : "usuarios"}</dt><dd className="type-headline tabular-nums">{euro(netWith(users))}</dd></div>
          ))}
        </dl>
      </section>
      </div>
    </div>
  );
};

export default AdminMoney;
