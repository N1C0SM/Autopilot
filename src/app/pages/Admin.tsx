import { lazy, Suspense, useCallback, useEffect, useMemo, useRef, useState } from "react";
import { useAuth } from "@/shared/contexts/AuthContext";
import { supabase } from "@/shared/integrations/supabase/client";
import { setAdminTrains } from "@/shared/lib/adminMode";
import { useNavigate } from "react-router-dom";
import { AlertCircle, Users as UsersIcon } from "lucide-react";
import { Spinner } from "@/shared/components/ui/spinner";
import AdminSidebar from "@/app/components/admin/AdminSidebar";
import AdminStats from "@/app/components/admin/AdminStats";
import { SidebarProvider, SidebarTrigger } from "@/shared/components/ui/sidebar";
import AdminMobileNav from "@/app/components/admin/AdminMobileNav";
import AdminMobileHeader from "@/app/components/admin/AdminMobileHeader";
import { useIsMobile } from "@/shared/hooks/use-mobile";
import { PaymentDot } from "@/shared/components/ui/status-badge";
import { EmptyState } from "@/shared/components/ui/empty-state";
import type { TestAccountKind } from "@/app/components/admin/CreateTestAccountDialog";
import { clientProfiles } from "@/shared/lib/adminMetrics";
import { listTestAccountIds } from "@/shared/lib/testAccounts";
import { Button } from "@/shared/components/ui/button";
import { Tabs, TabsList, TabsTrigger } from "@/shared/components/ui/tabs";
import { hapticSelection } from "@/shared/lib/native";
import { markStaffDevice } from "@/shared/lib/acquisition";
import { toast } from "sonner";
import { showsPaymentIndicator } from "@/shared/lib/paymentIndicator";
import { getConsumerPlan, type ConsumerPlan } from "@/shared/lib/entitlements";
import { ChipBar } from "@/app/components/admin/AdminOpsParts";
import type { Database } from "@/shared/integrations/supabase/types";

const AdminMetrics = lazy(() => import("@/app/components/admin/AdminMetrics"));
const AdminNotifications = lazy(() => import("@/app/components/admin/AdminNotifications"));
const UserList = lazy(() => import("@/app/components/admin/UserList"));
const UserDetail = lazy(() => import("@/app/components/admin/UserDetail"));
const PaymentModeToggle = lazy(() => import("@/app/components/admin/PaymentModeToggle"));
const AdminRoutines = lazy(() => import("@/app/components/admin/AdminRoutines"));
const ExerciseLibrary = lazy(() => import("@/app/components/admin/ExerciseLibrary"));
const TrainingRulesEditor = lazy(() => import("@/app/components/admin/TrainingRulesEditor"));
const PaymentReminders = lazy(() => import("@/app/components/admin/PaymentReminders"));
const SiteContentEditor = lazy(() => import("@/app/components/admin/SiteContentEditor"));
const BlogPostsEditor = lazy(() => import("@/app/components/admin/BlogPostsEditor"));
const TrainerManagement = lazy(() => import("@/app/components/admin/TrainerManagement"));
const EmailTemplatesEditor = lazy(() => import("@/app/components/admin/EmailTemplatesEditor"));
const GoalPhysiquesEditor = lazy(() => import("@/app/components/admin/GoalPhysiquesEditor"));
const ProductsAdmin = lazy(() => import("@/app/components/admin/ProductsAdmin"));
const LibraryDrive = lazy(() => import("@/app/components/admin/LibraryDrive"));
const SettingsPanel = lazy(() => import("@/app/components/SettingsPanel"));
const RoadmapAdmin = lazy(() => import("@/app/components/admin/RoadmapAdmin"));
const AcquisitionPanel = lazy(() => import("@/app/components/admin/AcquisitionPanel"));

// Precarga en segundo plano las secciones más usadas para que abran sin espera.
if (typeof window !== "undefined") {
  const preload = () => {
    void import("@/app/components/admin/ExerciseLibrary");
    void import("@/app/components/admin/TrainingRulesEditor");
    void import("@/app/components/admin/GoalPhysiquesEditor");
    void import("@/app/components/admin/UserList");
    void import("@/app/components/admin/AdminMetrics");
  };
  const ric = (window as unknown as { requestIdleCallback?: (cb: () => void) => void }).requestIdleCallback;
  if (ric) ric(preload); else setTimeout(preload, 1500);
}

export interface Profile {
  user_id: string;
  email: string;
  name?: string | null;
  avatar_url?: string | null;
  plan_status: string;
  payment_status: string;
  created_at: string;
  travel_mode_until?: string | null;
  travel_equipment?: string | null;
  subscription_tier?: string | null;
  subscription_status?: string | null;
  subscription_end?: string | null;
  stripe_payment_id?: string | null;
  cycle_start_date?: string | null;
  renewal_decision?: string | null;
}

export type AdminSection = "dashboard" | "alerts" | "metrics" | "acquisition" | "users" | "trainers" | "reminders" | "exercises" | "routines" | "drive" | "rules" | "landing" | "blog" | "physiques" | "payments" | "emails" | "products" | "account" | "roadmap";

const SECTION_TITLES: Record<AdminSection, string> = {
  dashboard: "Dashboard",
  alerts: "Avisos",
  metrics: "Crecimiento",
  acquisition: "Crecimiento",
  users: "Usuarios",
  trainers: "Entrenadores",
  reminders: "Recordatorios",
  exercises: "Ejercicios",
  routines: "Rutinas",
  drive: "Drive · Libros",
  rules: "Reglas",
  landing: "Landing",
  blog: "Blog",
  physiques: "Físicos",
  payments: "Pagos",
  emails: "Emails",
  products: "Planes y productos",
  account: "Mi cuenta",
  roadmap: "Roadmap",
};

const Admin = () => {
  const { user, signOut } = useAuth();
  const navigate = useNavigate();
  const [isAdmin, setIsAdmin] = useState(false);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState(false);
  const [allUsers, setAllUsers] = useState<Profile[]>([]);
  const [adminIds, setAdminIds] = useState<Set<string>>(new Set());
  const [trainerIds, setTrainerIds] = useState<Set<string>>(new Set());
  const [selectedUser, setSelectedUser] = useState<Profile | null>(null);
  const [dashboardPlan, setDashboardPlan] = useState<"all" | ConsumerPlan>("all");
  const [exerciseCount, setExerciseCount] = useState<number | null>(null);
  const [roadmapCount, setRoadmapCount] = useState<number | null>(null);
  const [adminNotifications, setAdminNotifications] = useState<Database["public"]["Tables"]["admin_notifications"]["Row"][]>([]);
  const [adminNotificationsLoading, setAdminNotificationsLoading] = useState(false);
  const [adminNotificationsError, setAdminNotificationsError] = useState(false);
  const [section, setSection] = useState<AdminSection>(() =>
    { const requested = new URLSearchParams(window.location.search).get("s"); if (requested === "metrics") return "acquisition"; return requested && Object.prototype.hasOwnProperty.call(SECTION_TITLES, requested) ? requested as AdminSection : "dashboard"; });
  // Crecimiento agrupa Captación (de dónde vienen) y Negocio (cuánto vale); «metrics» abre la pestaña Negocio.
  const [growthTab, setGrowthTab] = useState<"captacion" | "negocio">(() =>
    new URLSearchParams(window.location.search).get("s") === "metrics" ? "negocio" : "captacion");
  const isMobile = useIsMobile();
  // Quien abre Admin es del equipo: sus visitas a la web no cuentan en Captación.
  useEffect(() => { markStaffDevice(); }, []);
  const contentRef = useRef<HTMLElement>(null);

  const [testIds, setTestIds] = useState<Set<string>>(new Set());

  const refreshUsers = useCallback(async () => {
    const [profilesResult, rolesResult, testResult] = await Promise.all([
      supabase.from("profiles").select("user_id, email, name, avatar_url, plan_status, payment_status, created_at, travel_mode_until, travel_equipment, subscription_tier, subscription_status, subscription_end, stripe_payment_id"),
      supabase.from("user_roles").select("user_id, role").in("role", ["admin", "trainer"]),
      listTestAccountIds(),
    ]);
    if (profilesResult.error) throw profilesResult.error;
    if (rolesResult.error) throw rolesResult.error;
    const tests = testResult;
    setAllUsers(profilesResult.data || []);
    setAdminIds(new Set((rolesResult.data || []).filter((role) => role.role === "admin").map((role) => role.user_id)));
    setTrainerIds(new Set((rolesResult.data || []).filter((role) => role.role === "trainer").map((role) => role.user_id)));
    setTestIds(tests);
    setLoadError(false);
    return clientProfiles(profilesResult.data || [], new Set([...(rolesResult.data || []).map((role) => role.user_id), ...tests]));
  }, []);

  const refreshDashboardCounts = useCallback(async () => {
    const [exercisesResult, roadmapResult] = await Promise.all([
      supabase.from("exercises").select("id", { count: "exact", head: true }),
      supabase.from("roadmap_items").select("id", { count: "exact", head: true }),
    ]);
    if (!exercisesResult.error) setExerciseCount(exercisesResult.count ?? 0);
    if (!roadmapResult.error) setRoadmapCount(roadmapResult.count ?? 0);
  }, []);

  const refreshAdminNotifications = useCallback(async () => {
    setAdminNotificationsLoading(true);
    try {
      const { data, error } = await supabase
        .from("admin_notifications")
        .select("*")
        .order("created_at", { ascending: false })
        .limit(100);
      if (error) throw error;
      setAdminNotifications(data ?? []);
      setAdminNotificationsError(false);
    } catch {
      setAdminNotificationsError(true);
    } finally {
      setAdminNotificationsLoading(false);
    }
  }, []);

  const clients = useMemo(() => clientProfiles(allUsers, new Set([...adminIds, ...trainerIds, ...testIds])), [allUsers, adminIds, trainerIds, testIds]);

  const loadAdmin = useCallback(async () => {
    if (!user) return;
    setLoading(true);
    try {
      const { data, error } = await supabase.rpc("has_role", { _user_id: user.id, _role: "admin" });
      if (error) throw error;
      if (!data) {
        navigate("/dashboard");
        return;
      }
      setIsAdmin(true);
      await refreshUsers();
      void refreshDashboardCounts();
    } catch {
      setLoadError(true);
    } finally {
      setLoading(false);
    }
  }, [user, navigate, refreshUsers, refreshDashboardCounts]);

  useEffect(() => { void loadAdmin(); }, [loadAdmin]);

  useEffect(() => {
    if (!isAdmin) return;
    void refreshAdminNotifications();
    const channel = supabase
      .channel("admin-subscription-notifications")
      .on("postgres_changes", { event: "*", schema: "public", table: "admin_notifications" }, () => {
        void refreshAdminNotifications();
      })
      .subscribe();
    return () => { void supabase.removeChannel(channel); };
  }, [isAdmin, refreshAdminNotifications]);

  const refreshRoles = async () => {
    try { await refreshUsers(); } catch { toast.error("No se pudieron actualizar las cuentas"); }
  };

  const updateUserInList = (userId: string, updates: Partial<Profile>) => {
    setAllUsers((u) => u.map((p) => p.user_id === userId ? { ...p, ...updates } : p));
    setSelectedUser((p) => p?.user_id === userId ? { ...p, ...updates } : p);
  };

  const handleTestAccountCreated = (profile: Profile, kind: TestAccountKind) => {
    setAllUsers((current) => [profile, ...current.filter((item) => item.user_id !== profile.user_id)]);
    if (kind === "admin") {
      setAdminIds((current) => new Set(current).add(profile.user_id));
    } else if (kind === "trainer") {
      setTrainerIds((current) => new Set(current).add(profile.user_id));
    }
  };

  const handleSelectUser = (u: Profile) => {
    setSelectedUser(u);
    setSection("users");
  };

  const handleNavigate = (target: AdminSection) => {
    const s = target === "metrics" ? "acquisition" : target;
    if (target === "metrics") setGrowthTab("negocio");
    setSection(s);
    window.history.replaceState(null, "", `${window.location.pathname}?s=${target}`);
    if (s !== "users") setSelectedUser(null);
  };

  const markAdminNotificationRead = async (id: string) => {
    const readAt = new Date().toISOString();
    const { error } = await supabase.from("admin_notifications").update({ read_at: readAt }).eq("id", id);
    if (error) {
      toast.error("No se pudo actualizar el aviso");
      return;
    }
    setAdminNotifications((current) => current.map((item) => item.id === id ? { ...item, read_at: readAt } : item));
  };

  const markAllAdminNotificationsRead = async () => {
    const unreadIds = adminNotifications.filter((item) => !item.read_at).map((item) => item.id);
    if (!unreadIds.length) return;
    const readAt = new Date().toISOString();
    const { error } = await supabase.from("admin_notifications").update({ read_at: readAt }).in("id", unreadIds);
    if (error) {
      toast.error("No se pudieron actualizar los avisos");
      return;
    }
    setAdminNotifications((current) => current.map((item) => item.read_at ? item : { ...item, read_at: readAt }));
  };

  if (loading) {
    return (
      <div className="flex min-h-screen items-center justify-center bg-background">
        <Spinner size="lg" />
      </div>
    );
  }

  if (loadError) {
    return (
      <div className="flex min-h-screen items-center justify-center bg-background px-4">
        <EmptyState
          icon={AlertCircle}
          title="No se pudo cargar"
          description="No se pudieron cargar las cuentas y sus permisos."
          action={<Button size="lg" onClick={() => { void loadAdmin(); }}>Reintentar</Button>}
        />
      </div>
    );
  }

  if (!isAdmin) return null;

  // La cuenta con la sesión abierta también aparece (en su grupo de admin).
  const users = allUsers;

  // Una ficha abierta es una pantalla empujada: su barra lleva el nombre y "‹ Usuarios".
  const detailUser = section === "users" ? selectedUser : null;
  const sectionTitle = detailUser
    ? detailUser.name?.trim() || detailUser.email.split("@")[0] || "Usuario"
    : SECTION_TITLES[section];
  const closeUserDetail = () => setSelectedUser(null);

  const handleSignOut = async () => { sessionStorage.removeItem("autopilot_section"); await signOut(); navigate("/login", { replace: true }); };

  const handleTrain = () => {
    if (!user) return;
    setAdminTrains(user.id, true);
    navigate(`/dashboard/user/${user.id}`);
  };

  return (
    <SidebarProvider>
      <div className="min-h-screen flex w-full bg-background">
        {!isMobile && (
          <AdminSidebar
            section={section}
            onNavigate={handleNavigate}
            userCount={users.length}
            notificationsCount={adminNotifications.filter((item) => !item.read_at).length}
            onTrain={handleTrain}
            onSignOut={handleSignOut}
          />
        )}

        <div className="flex min-w-0 flex-1 flex-col bg-background">
          <AdminMobileHeader
            title={sectionTitle}
            section={section}
            onNavigate={handleNavigate}
            onTrain={handleTrain}
            onSignOut={handleSignOut}
            contentRef={contentRef}
            layoutKey={`${section}:${detailUser?.user_id ?? ""}`}
            onBack={detailUser ? closeUserDetail : undefined}
            backLabel="Usuarios"
            notificationsCount={adminNotifications.filter((item) => !item.read_at).length}
          />

          <header className="app-chrome sticky top-0 z-50 hidden h-16 items-center gap-3 border-b px-5 md:flex lg:px-7">
            <SidebarTrigger />
          </header>

          <main
            ref={contentRef}
            className="mx-auto w-full max-w-[1680px] min-w-0 flex-1 overflow-x-hidden pl-[max(1rem,var(--safe-left,0px))] pr-[max(1rem,var(--safe-right,0px))] pb-[var(--mobile-nav-content-padding)] pt-2 sm:pl-[max(1.25rem,var(--safe-left,0px))] sm:pr-[max(1.25rem,var(--safe-right,0px))] md:px-7 md:pb-8 md:pt-7 lg:px-10 lg:pt-8"
          >
            {!detailUser && (
              // Rediseño 12-2026: la cabecera de la app (antetítulo y titular condensado), también en escritorio.
              <div className="pb-6 pt-1">
                <p className="type-kicker text-muted-foreground">Admin</p>
                <h1 data-nav-title className="type-large-title mt-1 md:[font-size:44px]">{sectionTitle}</h1>
              </div>
            )}
            <Suspense fallback={<div className="flex min-h-40 items-center justify-center" aria-hidden><Spinner /></div>}>
            {section === "dashboard" && (() => {
              const planOf = (u: Profile) => getConsumerPlan(u);
              const recent = [...clients].sort((a, b) => new Date(b.created_at).getTime() - new Date(a.created_at).getTime());
              const visibleUsers = dashboardPlan === "all" ? recent : recent.filter((u) => planOf(u) === dashboardPlan);
              const counts = {
                all: clients.length,
                free: clients.filter((u) => planOf(u) === "free").length,
                plus: clients.filter((u) => planOf(u) === "plus").length,
                coach: clients.filter((u) => planOf(u) === "coach").length,
              };
              const planFilters = [
                { value: "all" as const, label: `Todos (${counts.all})` },
                { value: "free" as const, label: `Free (${counts.free})` },
                { value: "plus" as const, label: `Plus (${counts.plus})` },
                ...(counts.coach > 0 ? [{ value: "coach" as const, label: `Coach (${counts.coach})` }] : []),
              ];
              return (
                <div className="w-full space-y-4">
                  <AdminStats users={clients} exerciseCount={exerciseCount} roadmapCount={roadmapCount} />

                  <section className="space-y-3">
                    <div className="flex flex-wrap items-start justify-between gap-3">
                      <div>
                        <p className="type-kicker text-muted-foreground">Usuarios</p>
                        <h2 className="type-title3 mt-1">Usuarios recientes</h2>
                      </div>
                      <div className="flex min-w-0 flex-1 flex-wrap items-center justify-end gap-2">
                        <ChipBar options={planFilters} value={dashboardPlan} onChange={(v) => setDashboardPlan(v as "all" | ConsumerPlan)} aria-label="Filtrar por plan" className="min-w-0" />
                        <Button variant="ghost" size="sm" className="shrink-0 text-primary" onClick={() => setSection("users")}>Ver todos</Button>
                      </div>
                    </div>
                    {clients.length === 0 ? (
                      <EmptyState icon={UsersIcon} title="Todavía no hay usuarios" description="Cuando alguien se registre aparecerá aquí." />
                    ) : visibleUsers.length === 0 ? (
                      <EmptyState icon={UsersIcon} title="Sin usuarios en este plan" description="Prueba con otro filtro." />
                    ) : (
                      <div className="flex flex-wrap gap-3">
                        {visibleUsers.slice(0, 6).map((u) => (
                          <button
                            key={u.user_id}
                            type="button"
                            onClick={() => handleSelectUser(u)}
                            className="surface-card flex min-w-[15rem] flex-1 items-center gap-3 rounded-card p-4 text-left transition-opacity active:opacity-70"
                          >
                            <span className="flex h-10 w-10 shrink-0 items-center justify-center rounded-full bg-secondary type-subhead font-semibold text-muted-foreground">
                              {(u.name?.trim() || u.email).charAt(0).toUpperCase()}
                            </span>
                            <span className="min-w-0 flex-1">
                              <span className="block truncate type-subhead font-semibold text-foreground">{u.name?.trim() || u.email}</span>
                              <span className="block truncate type-caption1 text-muted-foreground">
                                {new Date(u.created_at).toLocaleDateString("es-ES", { day: "numeric", month: "short" })} · {planOf(u)}
                              </span>
                            </span>
                            <span className="flex shrink-0 items-center gap-2">
                              {showsPaymentIndicator(u) && <PaymentDot status={u.payment_status} />}
                            </span>
                          </button>
                        ))}
                      </div>
                    )}
                  </section>
                </div>
              );
            })()}

            {section === "users" && (
              <div className="w-full">
                {!selectedUser ? (
                  <UserList
                    users={users}
                    adminIds={adminIds}
                    trainerIds={trainerIds}
                    onSelectUser={handleSelectUser}
                    onTestAccountCreated={handleTestAccountCreated}
                  />
                ) : (
                  <UserDetail
                    profile={selectedUser}
                    onBack={closeUserDetail}
                    onUpdate={updateUserInList}
                    isTargetTrainer={trainerIds.has(selectedUser.user_id)}
                    isTargetAdmin={adminIds.has(selectedUser.user_id)}
                    onDelete={(userId) => {
                      setAllUsers((u) => u.filter((p) => p.user_id !== userId));
                      setSelectedUser(null);
                    }}
                  />
                )}
              </div>
            )}

            {section === "alerts" && (
              <AdminNotifications
                notifications={adminNotifications}
                profiles={users}
                loading={adminNotificationsLoading}
                error={adminNotificationsError}
                onRefresh={() => { void refreshAdminNotifications(); }}
                onMarkRead={(id) => { void markAdminNotificationRead(id); }}
                onMarkAllRead={() => { void markAllAdminNotificationsRead(); }}
                onSelectUser={handleSelectUser}
              />
            )}

            {section === "trainers" && (
              <div className="w-full">
                <TrainerManagement
                  allUsers={users}
                  trainerIds={trainerIds}
                  adminIds={adminIds}
                  onRolesChange={refreshRoles}
                />
              </div>
            )}

            {section === "reminders" && (
              <div className="w-full">
                <PaymentReminders users={users.filter(u => !adminIds.has(u.user_id))} />
              </div>
            )}

            {section === "exercises" && (
              <div className="w-full">
                <ExerciseLibraryFull />
              </div>
            )}

            {section === "routines" && (
              <div className="w-full">
                <AdminRoutines />
              </div>
            )}

            {section === "drive" && (
              <div className="w-full">
                <LibraryDrive />
              </div>
            )}

            {section === "rules" && (
              <div className="w-full">
                <TrainingRulesEditor />
              </div>
            )}

            {section === "landing" && (
              <div className="w-full">
                <SiteContentEditor />
              </div>
            )}

            {section === "blog" && (
              <div className="w-full">
                <BlogPostsEditor />
              </div>
            )}

            {section === "physiques" && (
              <div className="w-full">
                <GoalPhysiquesEditor />
              </div>
            )}

            {section === "payments" && (
              <div className="w-full space-y-6">
                <PaymentModeToggle />
              </div>
            )}

            {section === "products" && <ProductsAdmin />}
            {section === "roadmap" && <RoadmapAdmin />}

            {section === "account" && (
              <div className="w-full">
                <SettingsPanel adminMode />
              </div>
            )}

            {section === "emails" && (
              <div className="w-full">
                <EmailTemplatesEditor />
              </div>
            )}

            {section === "acquisition" && (
              <div className="w-full space-y-5">
                <Tabs value={growthTab} onValueChange={(v) => { void hapticSelection(); setGrowthTab(v as "captacion" | "negocio"); }}>
                  <TabsList className="w-full" aria-label="Crecimiento">
                    <TabsTrigger value="captacion">Captación</TabsTrigger>
                    <TabsTrigger value="negocio">Negocio</TabsTrigger>
                  </TabsList>
                </Tabs>
                {growthTab === "captacion"
                  ? <AcquisitionPanel />
                  : <AdminMetrics users={clients} onRefresh={refreshUsers} />}
              </div>
            )}
            </Suspense>
          </main>

          {/* Navegación inferior (móvil / plegable cerrado) */}
          <AdminMobileNav section={section} onNavigate={handleNavigate} />
        </div>
      </div>
    </SidebarProvider>
  );
};

// Full-page exercise library (always open)
function ExerciseLibraryFull() {
  return (
    <div>
      <ExerciseLibrary />
    </div>
  );
}

export default Admin;
