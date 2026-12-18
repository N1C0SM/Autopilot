import { useEffect, useState } from "react";
import { Bell, CalendarSync, Dumbbell, Inbox, Target } from "lucide-react";
import { supabase } from "@/shared/integrations/supabase/client";
import { Sheet, SheetContent, SheetDescription, SheetHeader, SheetTitle, SheetTrigger } from "@/shared/components/ui/sheet";
import { Tabs, TabsList, TabsTrigger } from "@/shared/components/ui/tabs";
import { Button } from "@/shared/components/ui/button";
import { EmptyState } from "@/shared/components/ui/empty-state";
import { hapticTap } from "@/shared/lib/native";
import { noticeAgo } from "@/shared/lib/noticeTime";
import { skipAutoFocusOnTouch } from "@/app/components/user-core/skipAutoFocusOnTouch";

interface Notification {
  id: string;
  type: string;
  title: string;
  message: string;
  read: boolean;
  created_at: string;
}

interface Props {
  userId: string;
}

const groupByTime = (items: Notification[]) => {
  const startOfToday = new Date();
  startOfToday.setHours(0, 0, 0, 0);
  const startOfWeek = new Date(startOfToday);
  startOfWeek.setDate(startOfWeek.getDate() - ((startOfWeek.getDay() + 6) % 7));
  const groups = new Map<string, Notification[]>([["Hoy", []], ["Esta semana", []], ["Anteriores", []]]);
  for (const item of items) {
    const date = new Date(item.created_at);
    const title = date >= startOfToday ? "Hoy" : date >= startOfWeek ? "Esta semana" : "Anteriores";
    groups.get(title)?.push(item);
  }
  return [...groups].filter(([, rows]) => rows.length > 0);
};

const notificationCategory = (item: Notification): "Entreno" | "Progreso" | "Cuenta" => {
  if (item.type === "reminder") return "Entreno";
  if (item.type === "macros_adjusted") return "Progreso";
  return "Cuenta";
};

const NotificationsBell = ({ userId }: Props) => {
  const [notifications, setNotifications] = useState<Notification[]>([]);
  const [open, setOpen] = useState(false);
  const [category, setCategory] = useState("Todas");

  const unreadCount = notifications.filter((n) => !n.read).length;
  const filteredNotifications = category === "Todas"
    ? notifications
    : notifications.filter((item) => notificationCategory(item) === category);
  const notificationGroups = groupByTime(filteredNotifications);

  const fetchNotifications = async () => {
    const { data } = await supabase
      .from("notifications")
      .select("*")
      .eq("user_id", userId)
      .order("created_at", { ascending: false })
      .limit(20);
    if (data) setNotifications(data as unknown as Notification[]);
  };

  useEffect(() => {
    fetchNotifications();

    const channel = supabase
      .channel(`notifications-${userId}`)
      .on(
        "postgres_changes",
        { event: "INSERT", schema: "public", table: "notifications", filter: `user_id=eq.${userId}` },
        () => fetchNotifications()
      )
      .subscribe();

    return () => { supabase.removeChannel(channel); };
  }, [userId]);

  const [fresh, setFresh] = useState<Set<string>>(new Set());

  const markAllRead = async () => {
    const unreadIds = notifications.filter((n) => !n.read).map((n) => n.id);
    if (unreadIds.length === 0) return;

    await supabase
      .from("notifications")
      .update({ read: true })
      .in("id", unreadIds);

    setNotifications((prev) => prev.map((n) => ({ ...n, read: true })));
  };

  const handleOpen = (isOpen: boolean) => {
    // Las que estaban sin leer al abrir llevan el punto dorado en la hoja (como en la app).
    if (isOpen) setFresh(new Set(notifications.filter((n) => !n.read).map((n) => n.id)));
    setOpen(isOpen);
    if (isOpen) setCategory("Todas");
    if (isOpen && unreadCount > 0) {
      markAllRead();
    }
  };

  // Iconos informativos: en gris; el dorado queda para lo seleccionado y la acción.
  const typeIcon = (type: string) => {
    switch (type) {
      case "plan_renewed": return <CalendarSync className="text-muted-foreground" />;
      case "macros_adjusted": return <Target className="text-muted-foreground" />;
      case "reminder": return <Dumbbell className="text-muted-foreground" />;
      default: return <Inbox className="text-muted-foreground" />;
    }
  };

  return (
    <Sheet open={open} onOpenChange={handleOpen}>
      <SheetTrigger asChild>
        <Button
          variant="ghost"
          size="icon"
          className="relative h-11 w-11 hover:bg-transparent"
          aria-label={unreadCount > 0 ? `Notificaciones, ${unreadCount} sin leer` : "Notificaciones"}
          onClick={() => void hapticTap()}
        >
          {/* Mismo círculo que el avatar: todos los botones de la barra hablan igual. */}
          <span className="flex h-[30px] w-[30px] items-center justify-center">
            <Bell className="h-[17px] w-[17px]" strokeWidth={1.5} aria-hidden="true" />
          </span>
          {unreadCount > 0 && (
            <span className="absolute right-0.5 top-0.5 flex h-4 min-w-4 items-center justify-center rounded-chip bg-primary px-1 type-caption2 font-bold tabular-nums text-primary-foreground">
              {unreadCount > 9 ? "9+" : unreadCount}
            </span>
          )}
        </Button>
      </SheetTrigger>
      <SheetContent side="bottom" className="min-h-[50dvh] sm:mx-auto sm:max-w-md" onOpenAutoFocus={skipAutoFocusOnTouch}>
        <SheetHeader className="text-left">
          <p className="type-kicker text-muted-foreground">{fresh.size > 0 ? `${fresh.size} ${fresh.size === 1 ? "nueva" : "nuevas"}` : "Avisos"}</p>
          <SheetTitle className="type-large-title [font-size:34px]">Notificaciones</SheetTitle>
          <SheetDescription className="sr-only">Tus avisos recientes</SheetDescription>
        </SheetHeader>
        {notifications.length === 0 ? (
          // En positivo: sin avisos pendientes estás al día (igual que la app).
          <EmptyState
            icon={Bell}
            title="Todo al día"
            description="Aquí verás los cambios en tu plan y los recordatorios."
            className="py-16"
          />
        ) : (
          <div className="mt-4 space-y-4">
            <Tabs value={category} onValueChange={setCategory}>
              <TabsList aria-label="Filtrar notificaciones" className="flex w-full">
                {["Todas", "Entreno", "Progreso", "Cuenta"].map((item) => <TabsTrigger key={item} value={item}>{item}</TabsTrigger>)}
              </TabsList>
            </Tabs>
            {filteredNotifications.length === 0 ? (
              <EmptyState icon={Bell} title={`Sin avisos de ${category.toLowerCase()}`} description="Cuando haya novedades, aparecerán aquí." />
            ) : (
              <div className="space-y-4">
                {notificationGroups.map(([heading, items]) => (
                  <section key={heading} aria-label={heading}>
                    <h3 className="mb-2 type-title3">{heading}</h3>
                    <ul className="overflow-hidden rounded-card bg-card px-4">
                      {items.map((n, index) => {
                        const isNew = fresh.has(n.id);
                        return (
                          <li key={n.id} className={`flex items-start gap-3.5 py-3.5 ${index > 0 ? "sep-t" : ""}`}>
                            <span aria-hidden="true" className="mt-0.5 flex w-6 shrink-0 justify-center [&>svg]:h-5 [&>svg]:w-5">{typeIcon(n.type)}</span>
                            <div className="min-w-0 flex-1">
                              <div className="flex items-baseline gap-2">
                                <p className="min-w-0 flex-1 type-headline">{n.title}</p>
                                <span className="shrink-0 whitespace-nowrap type-kicker tabular-nums text-muted-foreground">{noticeAgo(n.created_at)}</span>
                              </div>
                              {n.message ? <p className="mt-1 type-subhead text-muted-foreground">{n.message}</p> : null}
                            </div>
                            {isNew ? <span aria-label="Nueva" className="mt-1.5 h-2 w-2 shrink-0 rounded-full bg-primary" /> : null}
                          </li>
                        );
                      })}
                    </ul>
                  </section>
                ))}
              </div>
            )}
          </div>
        )}
      </SheetContent>
    </Sheet>
  );
};

export default NotificationsBell;
