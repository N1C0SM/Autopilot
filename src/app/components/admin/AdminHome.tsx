import type { AdminSection, Profile } from "@/app/pages/Admin";
import { AdminNoticeRow } from "@/app/components/admin/AdminNotifications";
import { Avatar, AvatarFallback, AvatarImage } from "@/shared/components/ui/avatar";
import { ListGroup, ListRow } from "@/shared/components/ui/list";
import type { AdminNotice } from "@/shared/lib/adminNotices";
import { summarizeClientPlans } from "@/shared/lib/adminMetrics";
import { getConsumerPlan } from "@/shared/lib/entitlements";
import { showsPaymentIndicator } from "@/shared/lib/paymentIndicator";

const PLAN_LABEL = { free: "Gratis", plus: "Plus", coach: "Coach" } as const;

interface Props {
  users: Profile[];
  /** Rutinas enviadas por la gente que esperan respuesta. */
  toReview: number;
  notices: AdminNotice[] | null;
  onNavigate: (section: AdminSection) => void;
  onSelectUser: (user: Profile) => void;
  onOpenNotice: (notice: AdminNotice) => void;
}

/** Admin → Hoy (`AdminDashboardView` en la app): lo que te espera, cómo va y quién ha llegado. Lo que está a cero no sale. */
const AdminHome = ({ users, toReview, notices, onNavigate, onSelectUser, onOpenNotice }: Props) => {
  const { estimatedMonthly, activePlans } = summarizeClientPlans(users);
  const weekAgo = Date.now() - 7 * 864e5;
  const recent = [...users].sort((a, b) => b.created_at.localeCompare(a.created_at));
  const todo = ([
    { title: "Rutinas por revisar", count: toReview, section: "routines" },
    { title: "Sin pagar", count: users.filter((u) => showsPaymentIndicator(u) && u.payment_status === "unpaid").length, section: "users" },
    { title: "Esperan su plan", count: users.filter((u) => u.plan_status === "plan_pending").length, section: "users" },
  ] as const).filter((row) => row.count > 0);
  // Las rutinas por revisar ya están arriba: aquí, el resto de lo que no has leído.
  const unread = (notices ?? []).filter((notice) => !notice.read && notice.target !== "routines").slice(0, 3);

  return (
    <div className="mx-auto w-full max-w-3xl space-y-6 lg:grid lg:max-w-none lg:grid-cols-2 lg:items-start lg:gap-6 lg:space-y-0">
      <ListGroup header="Te espera">
        {todo.map((row) => (
          <ListRow key={row.title} title={row.title} value={<span className="font-semibold tabular-nums text-foreground">{row.count}</span>} chevron onClick={() => onNavigate(row.section)} />
        ))}
        {unread.map((notice) => <AdminNoticeRow key={notice.id} notice={notice} onOpen={onOpenNotice} />)}
        {todo.length + unread.length === 0 && <ListRow title="Todo al día" subtitle="No tienes nada pendiente." />}
        <ListRow title="Todos los avisos" chevron onClick={() => onNavigate("alerts")} />
      </ListGroup>

      <button type="button" onClick={() => onNavigate("acquisition")} aria-label="Ver crecimiento" className="surface-card grid w-full grid-cols-3 gap-3 p-4 lg:order-first lg:col-span-2 lg:p-6 text-left transition-opacity active:opacity-60">
        {[
          { label: "Usuarios", value: String(users.length) },
          { label: "Nuevos, 7 días", value: String(users.filter((u) => new Date(u.created_at).getTime() >= weekAgo).length) },
          { label: `Al mes, ${activePlans} de pago`, value: `${estimatedMonthly.toLocaleString("es-ES", { maximumFractionDigits: 0 })} €` },
        ].map((figure) => (
          <span key={figure.label} className="min-w-0">
            <span className="block truncate type-title1 tabular-nums">{figure.value}</span>
            <span className="mt-0.5 block type-footnote text-muted-foreground">{figure.label}</span>
          </span>
        ))}
      </button>

      <ListGroup header="Últimos en llegar">
        {recent.length === 0 && <ListRow title="Nadie nuevo de momento" subtitle="Las cuentas de prueba y las del equipo no cuentan." />}
        {recent.slice(0, 5).map((u) => {
          const name = u.name?.trim() || u.email;
          return (
            <ListRow
              key={u.user_id}
              onClick={() => onSelectUser(u)}
              leading={<Avatar className="h-9 w-9"><AvatarImage src={u.avatar_url || undefined} alt="" /><AvatarFallback className="type-footnote font-semibold text-muted-foreground">{name.charAt(0).toUpperCase()}</AvatarFallback></Avatar>}
              title={<span className="block truncate">{name}</span>}
              subtitle={`${new Date(u.created_at).toLocaleDateString("es-ES", { day: "numeric", month: "short" })} · ${PLAN_LABEL[getConsumerPlan(u)]}`}
              chevron
            />
          );
        })}
        {recent.length > 0 && <ListRow title="Ver todos" chevron onClick={() => onNavigate("users")} />}
      </ListGroup>
    </div>
  );
};

export default AdminHome;
