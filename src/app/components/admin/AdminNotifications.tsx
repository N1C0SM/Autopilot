import { Bell, XCircle } from "lucide-react";
import { Button } from "@/shared/components/ui/button";
import { EmptyState } from "@/shared/components/ui/empty-state";
import { Spinner } from "@/shared/components/ui/spinner";
import { ListRow } from "@/shared/components/ui/list";
import type { AdminNotice } from "@/shared/lib/adminNotices";
import { noticeAgo } from "@/shared/lib/noticeTime";

interface Props {
  /** Sin cargar todavía: null. */
  notices: AdminNotice[] | null;
  error: boolean;
  onRefresh: () => void;
  onOpen: (notice: AdminNotice) => void;
  onMarkAllRead: () => void;
}

/** Una fila por aviso: tocarla la marca como leída y te lleva a donde se resuelve. */
export function AdminNoticeRow({ notice, onOpen }: { notice: AdminNotice; onOpen: (notice: AdminNotice) => void }) {
  return (
    <ListRow
      title={<span className={notice.read ? undefined : "font-semibold"}>{notice.title}</span>}
      subtitle={notice.detail}
      value={
        <span className="flex items-center gap-2 type-footnote tabular-nums">
          {noticeAgo(notice.at)}
          {!notice.read && <span role="img" aria-label="Sin leer" className="h-2 w-2 rounded-full bg-[hsl(var(--brand))]" />}
        </span>
      }
      chevron={notice.target !== null}
      onClick={() => onOpen(notice)}
    />
  );
}

/** Admin → Avisos (`AdminNotificationsView` en la app): rutinas que revisar, cancelaciones y el lanzamiento, en una lista. */
const AdminNotifications = ({ notices, error, onRefresh, onOpen, onMarkAllRead }: Props) => {
  if (!notices) {
    return error ? (
      <EmptyState
        icon={XCircle}
        title="No se han podido cargar los avisos"
        description="Comprueba la conexión e inténtalo de nuevo."
        action={<Button size="lg" onClick={onRefresh}>Reintentar</Button>}
      />
    ) : <div className="flex min-h-40 items-center justify-center"><Spinner /></div>;
  }
  if (notices.length === 0) {
    return <EmptyState icon={Bell} title="Todo al día" description="Aquí verás las rutinas por revisar, las cancelaciones y cuándo se puede lanzar." />;
  }
  return (
    <section aria-label="Avisos" className="mx-auto w-full max-w-3xl space-y-4 lg:mx-0">
      <div className="surface-card px-4">
        {notices.map((notice) => <AdminNoticeRow key={notice.id} notice={notice} onOpen={onOpen} />)}
      </div>
      {notices.some((notice) => !notice.read) && (
        <Button variant="secondary" size="lg" className="w-full" onClick={onMarkAllRead}>Marcar todo como leído</Button>
      )}
    </section>
  );
};

export default AdminNotifications;
