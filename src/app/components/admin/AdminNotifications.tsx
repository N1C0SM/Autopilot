import { Bell, CalendarClock, Check, CheckCheck, RefreshCw, XCircle } from "lucide-react";
import { Button } from "@/shared/components/ui/button";
import { EmptyState } from "@/shared/components/ui/empty-state";
import { Spinner } from "@/shared/components/ui/spinner";
import type { Database } from "@/shared/integrations/supabase/types";
import type { Profile } from "@/app/pages/Admin";
import { noticeAgo } from "@/shared/lib/noticeTime";

type AdminNotification = Database["public"]["Tables"]["admin_notifications"]["Row"];

interface Props {
  notifications: AdminNotification[];
  profiles: Profile[];
  loading: boolean;
  error: boolean;
  onRefresh: () => void;
  onMarkRead: (id: string) => void;
  onMarkAllRead: () => void;
  onSelectUser: (profile: Profile) => void;
}

const PLAN_LABEL: Record<AdminNotification["plan_key"], string> = {
  plus: "Plus",
  coach: "Coach",
};

const AdminNotifications = ({
  notifications,
  profiles,
  loading,
  error,
  onRefresh,
  onMarkRead,
  onMarkAllRead,
  onSelectUser,
}: Props) => {
  const unreadCount = notifications.filter((notification) => !notification.read_at).length;
  const profilesById = new Map(profiles.map((profile) => [profile.user_id, profile]));

  return (
    <section aria-label="Avisos de suscripción" className="space-y-5">
      <header className="flex flex-wrap items-end justify-between gap-3">
        <div className="max-w-xl">
          <p className="type-kicker text-muted-foreground">Seguimiento</p>
          <h2 className="type-title2 mt-1">Actividad de suscripciones</h2>
          <p className="mt-1 type-subhead text-muted-foreground">
            Cancelaciones de Plus y Coach recibidas desde Stripe.
          </p>
        </div>
        <div className="flex items-center gap-2">
          {unreadCount > 0 && (
            <Button variant="plain" size="sm" onClick={onMarkAllRead} className="gap-1.5">
              <CheckCheck className="h-4 w-4" aria-hidden="true" />
              Marcar al día
            </Button>
          )}
          <Button variant="secondary" size="icon" aria-label="Actualizar avisos" onClick={onRefresh}>
            <RefreshCw className="h-4 w-4" aria-hidden="true" />
          </Button>
        </div>
      </header>

      <div className="flex items-center gap-2 type-footnote text-muted-foreground" aria-live="polite">
        <Bell className="h-4 w-4" aria-hidden="true" />
        {unreadCount === 0 ? "Todo al día" : `${unreadCount} ${unreadCount === 1 ? "aviso nuevo" : "avisos nuevos"}`}
      </div>

      {loading ? (
        <div className="flex min-h-40 items-center justify-center"><Spinner /></div>
      ) : error ? (
        <EmptyState
          icon={XCircle}
          title="No se han podido cargar los avisos"
          description="Comprueba la conexión e inténtalo de nuevo."
          action={<Button size="lg" onClick={onRefresh}>Reintentar</Button>}
        />
      ) : notifications.length === 0 ? (
        <EmptyState
          icon={Bell}
          title="Sin cancelaciones"
          description="Cuando alguien programe o complete la cancelación de su plan, aparecerá aquí."
        />
      ) : (
        <ol className="surface-card divide-y divide-border/70 overflow-hidden rounded-card">
          {notifications.map((notification) => {
            const profile = profilesById.get(notification.user_id);
            const plan = PLAN_LABEL[notification.plan_key] ?? "Plan de pago";
            const scheduled = notification.kind === "scheduled_cancel";
            const displayName = profile?.name?.trim() || profile?.email || "Cuenta eliminada";
            const endDate = notification.period_end
              ? new Date(notification.period_end).toLocaleDateString("es-ES", { day: "numeric", month: "long", year: "numeric" })
              : null;

            return (
              <li
                key={notification.id}
                className={`flex items-start gap-3.5 px-4 py-4 sm:px-5 ${notification.read_at ? "" : "bg-primary/[0.035]"}`}
              >
                <span className={`mt-0.5 flex h-10 w-10 shrink-0 items-center justify-center rounded-full ${notification.read_at ? "bg-secondary text-muted-foreground" : "bg-primary/[0.12] text-primary"}`}>
                  {scheduled
                    ? <CalendarClock className="h-5 w-5" aria-hidden="true" />
                    : <XCircle className="h-5 w-5" aria-hidden="true" />}
                </span>
                <div className="min-w-0 flex-1">
                  <div className="flex flex-wrap items-center gap-x-2 gap-y-1">
                    <p className="type-headline">{scheduled ? "Cancelación programada" : "Suscripción finalizada"}</p>
                    <span className="rounded-full bg-secondary px-2.5 py-1 type-caption1 text-muted-foreground">{plan}</span>
                    {!notification.read_at && <span className="rounded-full bg-primary/[0.12] px-2.5 py-1 type-caption1 font-semibold text-primary">Nuevo</span>}
                    <span className="ml-auto whitespace-nowrap type-footnote tabular-nums text-muted-foreground">{noticeAgo(notification.created_at)}</span>
                  </div>
                  <p className="mt-1 type-subhead text-muted-foreground">
                    <span className="font-medium text-foreground">{displayName}</span>
                    {scheduled
                      ? ` ha solicitado cancelar ${plan}${endDate ? `; mantiene el acceso hasta el ${endDate}` : ""}.`
                      : ` ya no tiene activa su suscripción ${plan}.`}
                  </p>
                  <div className="mt-2 flex items-center gap-3">
                    {profile && (
                      <button
                        type="button"
                        className="min-h-11 type-footnote font-semibold text-primary transition-opacity active:opacity-60"
                        onClick={() => onSelectUser(profile)}
                      >
                        Ver ficha
                      </button>
                    )}
                    {notification.read_at ? (
                      <span className="type-footnote text-muted-foreground">Leído</span>
                    ) : (
                      <button
                        type="button"
                        className="inline-flex min-h-11 items-center gap-1.5 type-footnote text-muted-foreground transition-colors hover:text-foreground"
                        onClick={() => onMarkRead(notification.id)}
                        aria-label={`Marcar como leído: ${displayName}`}
                      >
                        <Check className="h-4 w-4" aria-hidden="true" />
                        Marcar leído
                      </button>
                    )}
                  </div>
                </div>
              </li>
            );
          })}
        </ol>
      )}
    </section>
  );
};

export default AdminNotifications;
