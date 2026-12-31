import { lazy, Suspense, useCallback, useEffect, useMemo, useRef, useState } from "react";
import { useAuth } from "@/shared/contexts/AuthContext";
import { supabase } from "@/shared/integrations/supabase/client";
import { setAdminTrains } from "@/shared/lib/adminMode";
import { useNavigate } from "react-router-dom";
import { AlertCircle } from "lucide-react";
import { Spinner } from "@/shared/components/ui/spinner";
import AdminSidebar from "@/app/components/admin/AdminSidebar";
import AdminHome from "@/app/components/admin/AdminHome";
import AdminManage from "@/app/components/admin/AdminManage";
import { SidebarProvider, SidebarTrigger } from "@/shared/components/ui/sidebar";
import AdminMobileNav, { adminTabOf } from "@/app/components/admin/AdminMobileNav";
import HelpChat from "@/app/components/dashboard/HelpChat";
import AdminMobileHeader from "@/app/components/admin/AdminMobileHeader";
import { useIsMobile } from "@/shared/hooks/use-mobile";
import { EmptyState } from "@/shared/components/ui/empty-state";
import type { TestAccountKind } from "@/app/components/admin/CreateTestAccountDialog";
import { clientProfiles } from "@/shared/lib/adminMetrics";
import { listTestAccountIds } from "@/shared/lib/testAccounts";
import { Button } from "@/shared/components/ui/button";
import { Tabs, TabsList, TabsTrigger } from "@/shared/components/ui/tabs";
import { hapticSelection } from "@/shared/lib/native";
import { markStaffDevice } from "@/shared/lib/acquisition";
import { toast } from "sonner";
import { loadAdminNotices, markAdminNoticesRead, type AdminNotice } from "@/shared/lib/adminNotices";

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
const AdminLook = lazy(() => import("@/app/components/admin/AdminLook"));
const EmailTemplatesEditor = lazy(() => import("@/app/components/admin/EmailTemplatesEditor"));
const GoalPhysiquesEditor = lazy(() => import("@/app/components/admin/GoalPhysiquesEditor"));
const ProductsAdmin = lazy(() => import("@/app/components/admin/ProductsAdmin"));
const LibraryDrive = lazy(() => import("@/app/components/admin/LibraryDrive"));
const SettingsPanel = lazy(() => import("@/app/components/SettingsPanel"));
const RoadmapAdmin = lazy(() => import("@/app/components/admin/RoadmapAdmin"));
const AdminFeedback = lazy(() => import("@/app/components/admin/AdminFeedback"));
const AdminMoney = lazy(() => import("@/app/components/admin/AdminMoney"));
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

export type AdminSection = "dashboard" | "manage" | "alerts" | "metrics" | "acquisition" | "users" | "trainers" | "reminders" | "exercises" | "routines" | "drive" | "rules" | "landing" | "blog" | "physiques" | "payments" | "emails" | "products" | "account" | "roadmap" | "money" | "look" | "feedback";

const SECTION_TITLES: Record<AdminSection, string> = {
  dashboard: "Hoy",
  manage: "Gestionar",
  alerts: "Avisos",
  metrics: "Crecimiento",
  acquisition: "Crecimiento",
  users: "Usuarios",
  trainers: "Entrenadores",
  reminders: "Recordatorios de pago",
  exercises: "Ejercicios",
  routines: "Rutinas",
  drive: "Libros",
  rules: "Reglas",
  landing: "Página web",
  blog: "Blog",
  physiques: "Físicos",
  payments: "Pagos",
  emails: "Correos",
  products: "Planes y precios",
  account: "Mi cuenta",
  roadmap: "Roadmap",
  money: "Dinero",
  look: "Iconos y fotos",
  feedback: "Sugerencias",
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
  const [toReview, setToReview] = useState(0);
  const [notices, setNotices] = useState<AdminNotice[] | null>(null);
  const [noticesFailed, setNoticesFailed] = useState(false);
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

  /** Rutinas enviadas que esperan respuesta. Sin esa columna todavía, ninguna. */
  const refreshToReview = useCallback(async () => {
    const { count, error } = await (supabase.from as unknown as (table: string) => {
      select: (columns: string, options: { count: "exact"; head: true }) => { eq: (column: string, value: boolean) => PromiseLike<{ count: number | null; error: unknown }> };
    }).call(supabase, "routine_templates").select("id", { count: "exact", head: true }).eq("in_review", true);
    if (!error) setToReview(count ?? 0);
  }, []);

  const userId = user?.id;
  const refreshNotices = useCallback(async () => {
    if (!userId) return;
    setNoticesFailed(false);
    try {
      setNotices(await loadAdminNotices(userId, new Map(allUsers.map((p) => [p.user_id, p.name?.trim() || p.email]))));
    } catch {
      setNoticesFailed(true);
    }
  }, [userId, allUsers]);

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
      void refreshToReview();
    } catch {
      setLoadError(true);
    } finally {
      setLoading(false);
    }
  }, [user, navigate, refreshUsers, refreshToReview]);

  useEffect(() => { void loadAdmin(); }, [loadAdmin]);

  useEffect(() => {
    if (!isAdmin) return;
    void refreshNotices();
    const channel = supabase
      .channel("admin-notices")
      .on("postgres_changes", { event: "*", schema: "public", table: "admin_notifications" }, () => { void refreshNotices(); })
      .on("postgres_changes", { event: "INSERT", schema: "public", table: "notifications", filter: `user_id=eq.${userId}` }, () => { void refreshNotices(); void refreshToReview(); })
      .subscribe();
    return () => { void supabase.removeChannel(channel); };
  }, [isAdmin, userId, refreshNotices, refreshToReview]);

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
    window.scrollTo({ top: 0 });
    const s = target === "metrics" ? "acquisition" : target;
    if (target === "metrics") setGrowthTab("negocio");
    setSection(s);
    window.history.replaceState(null, "", `${window.location.pathname}?s=${target}`);
    if (s !== "users") setSelectedUser(null);
  };

  /** Se marca al tocar y la red va detrás; si falla, vuelve a estar sin leer. */
  const markNoticesRead = async (read: AdminNotice[]) => {
    const pending = read.filter((notice) => !notice.read);
    if (!pending.length) return;
    const ids = new Set(pending.map((notice) => notice.id));
    const mark = (value: boolean) => setNotices((current) => current?.map((n) => (ids.has(n.id) ? { ...n, read: value } : n)) ?? null);
    mark(true);
    if (!(await markAdminNoticesRead(pending))) {
      mark(false);
      toast.error("No se pudo marcar como leído");
    }
  };

  const openNotice = (notice: AdminNotice) => {
    void markNoticesRead([notice]);
    const owner = notice.userId ? allUsers.find((p) => p.user_id === notice.userId) : undefined;
    if (owner) handleSelectUser(owner);
    else if (notice.target) handleNavigate(notice.target);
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
  const unread = notices?.filter((notice) => !notice.read).length ?? 0;
  const tab = adminTabOf(section);
  const me = allUsers.find((p) => p.user_id === user?.id);

  const handleSignOut = async () => { sessionStorage.removeItem("autopilot_section"); await signOut(); navigate("/login", { replace: true }); };

  const handleTrain = () => {
    if (!user) return;
    setAdminTrains(user.id, true);
    navigate(`/dashboard/user/${user.id}`);
  };

  // La misma pregunta que en la app de entrenar, pero de tu negocio.
  const helpChat = <HelpChat onOpenSection={(target) => handleNavigate(target as AdminSection)} />;

  return (
    <SidebarProvider>
      <div className="min-h-screen flex w-full bg-background">
        {!isMobile && (
          <AdminSidebar
            section={section}
            onNavigate={handleNavigate}
            userCount={users.length}
            notificationsCount={unread}
            onTrain={handleTrain}
            onSignOut={handleSignOut}
          />
        )}

        <div className="flex min-w-0 flex-1 flex-col bg-background">
          <AdminMobileHeader
            title={sectionTitle}
            contentRef={contentRef}
            layoutKey={`${section}:${detailUser?.user_id ?? ""}`}
            onBack={detailUser ? closeUserDetail : section !== tab ? () => handleNavigate(tab) : undefined}
            backLabel={detailUser ? "Usuarios" : SECTION_TITLES[tab]}
            onAccount={() => handleNavigate("account")}
            name={me?.name?.trim() || user?.email || ""}
            avatar={me?.avatar_url ?? ""}
            help={isMobile ? helpChat : null}
          />

          <header className="app-chrome sticky top-0 z-50 hidden h-16 items-center gap-3 border-b px-5 md:flex lg:px-7">
            <SidebarTrigger />
            <div className="flex-1" />
            {!isMobile && helpChat}
          </header>

          <main
            ref={contentRef}
            className="mx-auto w-full max-w-[1260px] min-w-0 flex-1 overflow-x-hidden pl-[max(1rem,var(--safe-left,0px))] pr-[max(1rem,var(--safe-right,0px))] pb-[var(--mobile-nav-content-padding)] pt-2 sm:pl-[max(1.25rem,var(--safe-left,0px))] sm:pr-[max(1.25rem,var(--safe-right,0px))] md:px-7 md:pb-8 md:pt-7 lg:px-10 lg:pt-8"
          >
            {!detailUser && (
              <div className="pb-5 pt-1">
                <h1 data-nav-title className="type-large-title">{sectionTitle}</h1>
              </div>
            )}
            <Suspense fallback={<div className="flex min-h-40 items-center justify-center" aria-hidden><Spinner /></div>}>
            {section === "dashboard" && (
              <AdminHome users={clients} toReview={toReview} notices={notices} onNavigate={handleNavigate} onSelectUser={handleSelectUser} onOpenNotice={openNotice} />
            )}

            {section === "manage" && <AdminManage onNavigate={handleNavigate} onTrain={handleTrain} onSignOut={handleSignOut} />}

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
                notices={notices}
                error={noticesFailed}
                onRefresh={() => { void refreshNotices(); }}
                onOpen={openNotice}
                onMarkAllRead={() => { void markNoticesRead(notices ?? []); }}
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
            {section === "look" && <AdminLook />}
            {section === "feedback" && <AdminFeedback users={allUsers} />}
            {section === "money" && <AdminMoney users={clients} />}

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
