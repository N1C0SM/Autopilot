import ChatImage from "@/app/components/habit/ChatImage";
import { useCallback, useEffect, useState } from "react";
import { MessageSquare, XCircle } from "lucide-react";
import { toast } from "sonner";
import type { Profile } from "@/app/pages/Admin";
import { Button } from "@/shared/components/ui/button";
import { EmptyState } from "@/shared/components/ui/empty-state";
import { ListGroup, ListRow } from "@/shared/components/ui/list";
import { Spinner } from "@/shared/components/ui/spinner";
import { cancelReasons, feedbackLabel, loadFeedback, markFeedbackRead, type FeedbackRow } from "@/shared/lib/feedback";
import { deleteMessage } from "@/shared/lib/groupChat";
import { noticeAgo } from "@/shared/lib/noticeTime";

/** Admin → Sugerencias (`AdminFeedbackView` en la app): lo que pide la gente y por qué cancela. Al abrirla, lo nuevo queda leído. */
const AdminFeedback = ({ users }: { users: Profile[] }) => {
  const [rows, setRows] = useState<FeedbackRow[] | null>(null);
  const [failed, setFailed] = useState(false);
  const load = useCallback(async () => {
    setFailed(false);
    const next = await loadFeedback();
    if (!next) { setFailed(true); return; }
    setRows(next);
    void markFeedbackRead(next.filter((r) => !r.read_at).map((r) => r.id));
  }, []);
  useEffect(() => { void load(); }, [load]);

  if (failed) return <EmptyState icon={XCircle} title="No se han podido cargar las sugerencias" description="Comprueba la conexión e inténtalo de nuevo." action={<Button size="lg" onClick={() => void load()}>Reintentar</Button>} />;
  if (!rows) return <div className="flex min-h-40 items-center justify-center"><Spinner /></div>;
  if (!rows.length) return <EmptyState icon={MessageSquare} title="Aún no hay sugerencias" description="Aquí verás lo que la gente pide y por qué cancela." />;
  const reasons = cancelReasons(rows);
  const removeMessage = async (row: FeedbackRow) => {
    if (!row.chat_message || !window.confirm("¿Borrar este mensaje del chat del grupo? No se puede deshacer.")) return;
    if (!(await deleteMessage(row.chat_message))) { toast.error("No se pudo borrar. Inténtalo de nuevo."); return; }
    setRows((list) => (list ?? []).map((item) => (item.chat_message === row.chat_message ? { ...item, chat_message: null } : item)));
    toast.success("Mensaje borrado.");
  };
  const who = (id: string) => { const p = users.find((u) => u.user_id === id); return p?.name?.trim() || p?.email || "Alguien"; };
  return (
    <div className="mx-auto w-full max-w-3xl space-y-6 lg:mx-0">
      {reasons.length > 0 && (
        <ListGroup header="Por qué cancelan">
          {reasons.map((r) => <ListRow key={r.title} title={r.title} value={<span className="font-semibold tabular-nums text-foreground">{r.count}</span>} />)}
        </ListGroup>
      )}
      <ul aria-label="Sugerencias" className="surface-card px-4">
        {rows.map((row) => (
          <li key={row.id} className="py-3.5 [&:not(:last-child)]:sep-b">
            <p className="flex items-center gap-2 type-footnote text-muted-foreground">
              <span className="min-w-0 flex-1 truncate">{feedbackLabel(row)} · {who(row.user_id)}</span>
              <span className="tabular-nums">{noticeAgo(row.created_at)}</span>
              {!row.read_at && <span role="img" aria-label="Nueva" className="h-2 w-2 rounded-full bg-[hsl(var(--brand))]" />}
            </p>
            {row.message && <p className={`mt-1 whitespace-pre-line break-words type-body ${row.read_at ? "" : "font-semibold"}`}>{row.message}</p>}
            {row.chat_message && row.message.includes("«Imagen»") && <ChatImage id={row.chat_message} className="mt-3 w-56" />}
            {row.chat_message && <Button type="button" variant="secondary" className="mt-3 h-11" onClick={() => void removeMessage(row)}>Borrar el mensaje</Button>}
          </li>
        ))}
      </ul>
    </div>
  );
};

export default AdminFeedback;
