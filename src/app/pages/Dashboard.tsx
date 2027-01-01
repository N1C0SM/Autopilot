import { openFriendNext } from "@/shared/lib/friendGroups";
import { LIBRARY_CHANGED, useGroupChatSync } from "@/shared/lib/groupChat";
import { claimPendingFriend } from "@/shared/lib/friendInvites";
import { syncMuscleRanks } from "@/app/components/habit/Friends";
import { avatarSrc } from "@/shared/lib/avatarChoices";
import { generatePlanGuarded } from "@/shared/lib/planShield";
import {
  addRoutine, canAddRoutine, commitRoutineChange, FREE_WORKOUT_NAME, freeSessionKey,
  copyName, routineKey, saveRoutineSessions, SESSION_LIMIT_MESSAGE, type RoutineChange, type RoutineCommit,
} from "@/shared/lib/customRoutines";
import type { CommunityStatus } from "@/shared/lib/communityPublishing";
import type { RoutineAsk } from "@/app/components/dashboard/RoutineLibrary";
import { acceptShared, dismissShared, twinMessage, twinRoutine, type RoutineFriend, type SharedRoutine, claimPendingRoutine, ROUTINE_LINK_ANSWERS } from "@/shared/lib/routineShares";
import { applyLibraryRoutine, fetchLibrary, ownSessions, replaceInPlan, routineFromDraft, routineFromWeek, saveLibrary, type LibraryRoutine } from "@/shared/lib/routineLibrary";
import { uploadRoutineCover } from "@/shared/lib/routineCover";
import { isScheduledRestDay, nextPendingSession, nextRoutineDay, ROUTINE_KEYS, routineSessions } from "@/shared/lib/routineOrder";
import { withSessionIdentity } from "@/shared/lib/sessionIdentity";
import type { Json } from "@/shared/integrations/supabase/types";
import { DASHBOARD_CHAT_ENABLED } from "@/shared/lib/releaseScope";
import { isActiveWorkoutToday, localDateKey, readActiveWorkout } from "@/shared/lib/activeWorkout";
import { readScreen, writeScreen } from "@/shared/lib/screenCache";
import { hasCoaching, hasNutrition, getConsumerPlan, type ConsumerPlan } from "@/shared/lib/entitlements";
import { PlanPaywall, CoachPendingAssignment } from "@/app/components/dashboard/PlanPaywall";
import { parseMacroTargets, resolveNutritionPreview } from "@/shared/lib/nutrition";
import { track } from "@/shared/lib/analytics";
import { SETTINGS_PAGE_TITLES } from "@/shared/lib/settingsPages";
import { lazy, Suspense, useCallback, useEffect, useLayoutEffect, useRef, useState } from "react";
import { useAuth } from "@/shared/contexts/AuthContext";
import { supabase } from "@/shared/integrations/supabase/client";
import { adminTrains } from "@/shared/lib/adminMode";
import { Button } from "@/shared/components/ui/button";
import { useNavigate, useSearchParams } from "react-router-dom";
import { Apple, ChevronLeft, Clock, Dumbbell } from "lucide-react";
import { Spinner } from "@/shared/components/ui/spinner";
import { Skeleton } from "@/shared/components/ui/skeleton";
import { EmptyState } from "@/shared/components/ui/empty-state";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/shared/components/ui/tabs";
import { hapticSelection, hapticTap } from "@/shared/lib/native";
import { toast } from "sonner";
import ResumeWorkoutBar from "@/app/components/dashboard/ResumeWorkoutBar";
import type { DayPlan } from "@/shared/types/training";
import { StreakFlame } from "@/app/components/habit/StreakFlame";
import GreetingHeader from "@/app/components/dashboard/GreetingHeader";
import { screenGreeting } from "@/shared/lib/greetings";
import HomeOverview from "@/app/components/dashboard/HomeOverview";
import ScheduledRestWarning from "@/app/components/dashboard/ScheduledRestWarning";
import RenewalFlow from "@/app/components/dashboard/RenewalFlow";
import UserSidebar from "@/app/components/UserSidebar";
import type { UserSection } from "@/app/components/UserSidebar";
import SettingsPanel from "@/app/components/SettingsPanel";
import { SidebarProvider, SidebarTrigger } from "@/shared/components/ui/sidebar";
import ReferralShare from "@/app/components/ReferralShare";
import MobileAppShell from "@/app/components/mobile/MobileAppShell";
import type { MobileTab } from "@/app/components/mobile/MobileTabBar";
import { useIsMobile } from "@/shared/hooks/use-mobile";
import PageHead from "@/web/components/PageHead";
import { euro, usePlanAvailability } from "@/shared/lib/planCatalog";
import { isIOSNative } from "@/shared/lib/platform";

import { useFreeCampaign } from "@/shared/lib/freeCampaign";
import { describeCheckoutError } from "@/shared/lib/checkoutErrors";
import BasicNutrition from "@/app/components/dashboard/BasicNutrition";
import { NUTRITION_TOUR, OPEN_PLUS, OPEN_PLUS_WELCOME, OPEN_TOUR, plusJustUnlocked, takeFirstTour, type TourSection } from "@/shared/lib/plusWelcome";
import type { HelpStep } from "@/shared/lib/helpTopics";

const AppTour = lazy(() => import("@/app/components/dashboard/AppTour"));
const FriendsButton = lazy(() => import("@/app/components/habit/FriendsButton"));
const HelpChat = lazy(() => import("@/app/components/dashboard/HelpChat"));
const PlusWelcome = lazy(() => import("@/app/components/dashboard/PlusWelcome"));
const Chat = lazy(() => import("@/app/components/Chat"));
const MealsList = lazy(() => import("@/app/components/dashboard/MealsList"));
const ProgressPhotos = lazy(() => import("@/app/components/dashboard/ProgressPhotos"));
const ProgressCharts = lazy(() => import("@/app/components/ProgressCharts"));
const WorkoutTracker = lazy(() => import("@/app/components/dashboard/WorkoutTracker"));
const TrainingPlanView = lazy(() => import("@/app/components/dashboard/TrainingPlanView"));
const WorkoutProgress = lazy(() => import("@/app/components/dashboard/WorkoutProgress"));
const Recursos = lazy(() => import("@/web/pages/Recursos"));
const ProgressScan = lazy(() => import("@/app/components/scan/ProgressScan"));
const PlanEditor = lazy(() => import("@/app/components/dashboard/PlanEditor"));
const FreeSessionBuilder = lazy(() => import("@/app/components/dashboard/FreeSessionBuilder"));
const RoutineEditor = lazy(() => import("@/app/components/dashboard/RoutineEditor"));
const RoutineLibrary = lazy(() => import("@/app/components/dashboard/RoutineLibrary"));
const ExerciseLibrarySheet = lazy(() => import("@/app/components/library/ExerciseLibrarySheet"));
const ExerciseLibraryPage = lazy(() => import("@/app/components/library/ExerciseLibrarySheet").then((m) => ({ default: m.ExerciseLibraryPage })));

const SectionFallback = () => (
  <Skeleton className="min-h-40 w-full rounded-media bg-card" aria-hidden />
);

/** Pantallas que se abren empujando desde una pestaña, no son pestañas. */
const PUSHED_TABS: MobileTab[] = ["settings", "resources"];
const PUSHED_WITH_NUTRITION: MobileTab[] = [...PUSHED_TABS, "nutrition"];
const todayRoutineDay = (date = new Date()) => ROUTINE_KEYS[(date.getDay() + 6) % 7];

export interface Profile {
  user_id: string;
  email: string;
  plan_status: string;
  payment_status: string;
  created_at: string;
}

interface Macros {
  protein: number;
  carbs: number;
  fats: number;
  calories?: number;
}

interface Meal {
  name: string;
  description: string;
}

/** Lo que se pinta del panel, tal cual se guarda para la próxima visita. */
interface DashboardSnapshot {
  profileName: string;
  profileAvatar: string;
  planStatus: string;
  paymentStatus: string;
  coaching: boolean;
  consumerPlan: ConsumerPlan;
  coachAssigned: boolean;
  nutrition: boolean;
  subscriptionTier: string;
  dayPlans: DayPlan[];
  macros: Macros | null;
  meals: Meal[];
  completedThisWeek: number;
  completedDays?: string[];
  completedTodayDays?: string[];
  completedToday: boolean;
  trainedDates?: string[];
  doneByDate?: Record<string, string[]>;
  macroEstimate?: Macros | null;
}


/** El entreno en marcha ya se ha reabierto en esta apertura. */
let openedOngoing = false;

const Dashboard = () => {
  const { user, signOut } = useAuth();
  const navigate = useNavigate();
  const isMobile = useIsMobile();
  useGroupChatSync(user?.id);
  /**
   * Copia de la última visita: el panel se abre al instante con ella y la red
   * refresca por detrás. Sin copia, el esqueleto de siempre.
   */
  const [cached] = useState<DashboardSnapshot | null>(
    () => (user ? readScreen<DashboardSnapshot>(user.id, "dashboard") : null),
  );
  const [profileName, setProfileName] = useState(cached?.profileName ?? "");
  const [profileAvatar, setProfileAvatar] = useState(cached?.profileAvatar ?? "");
  const [planStatus, setPlanStatus] = useState<string>(cached?.planStatus ?? "onboarding");
  const [paymentStatus, setPaymentStatus] = useState<string>(cached?.paymentStatus ?? "unpaid");
  const [coaching, setCoaching] = useState(cached?.coaching ?? false);
  const [consumerPlan, setConsumerPlan] = useState<ConsumerPlan>(cached?.consumerPlan ?? "free");
  const plans = usePlanAvailability();
  const campaign = useFreeCampaign();
  // La asignación de entrenador se conserva aunque el chat no forme parte del lanzamiento.
  const [coachAssigned, setCoachAssigned] = useState(cached?.coachAssigned ?? true);
  const [nutrition, setNutrition] = useState(cached?.nutrition ?? false);
  const [preparingNutrition, setPreparingNutrition] = useState(false);
  const [preparingRoutine, setPreparingRoutine] = useState(false);
  const [subscriptionTier, setSubscriptionTier] = useState<string>(cached?.subscriptionTier ?? "full");
  const [dayPlans, setDayPlans] = useState<DayPlan[]>(cached?.dayPlans ?? []);
  const [macros, setMacros] = useState<Macros | null>(cached?.macros ?? null);
  const [meals, setMeals] = useState<Meal[]>(cached?.meals ?? []);
  const [loading, setLoading] = useState(!cached);
  const [loadError, setLoadError] = useState(false);
  const lastFetchRef = useRef(0);
  const [searchParams] = useSearchParams();
  const [section, setSectionState] = useState<MobileTab>(() => {
    const fromParam = searchParams.get("section");
    if (fromParam && ["home", "training", "library", "nutrition", "chat", "progress", "settings", "resources"].includes(fromParam)) {
      return fromParam as MobileTab;
    }
    try {
      const saved = sessionStorage.getItem("autopilot_section");
      if (saved && ["home", "training", "library", "nutrition", "chat", "progress", "settings", "resources"].includes(saved)) return saved as MobileTab;
    } catch { /* storage no disponible */ }
    return "home";
  });
  const setSection = useCallback((s: MobileTab) => {
    setSectionState(s);
    try { sessionStorage.setItem("autopilot_section", s); } catch { /* storage no disponible */ }
  }, []);
  const [visited, setVisited] = useState<MobileTab[]>(() => [section]);
  useEffect(() => {
    setVisited((v) => (v.includes(section) ? v : [...v, section]));
  }, [section]);
  // Al salir de Entrenar se limpia el día pedido: si se vuelve a tocar el mismo
  // día en «Hoy», la rutina semanal vuelve a abrirse en ese día.
  useEffect(() => {
    if (section !== "training") { setPlanFocusDay(undefined); }
  }, [section]);
  // Invitación aceptada antes de tener cuenta: se añade al entrar.
  const signedIn = Boolean(user);
  useEffect(() => {
    if (signedIn) void claimPendingFriend().then((added) => { if (added) toast.success("Ya entrenáis juntos."); }).catch(() => undefined);
    // Rutina abierta desde un enlace: espera arriba en Entreno.
    if (signedIn) void claimPendingRoutine(supabase as unknown as Parameters<typeof claimPendingRoutine>[0]).then((answer) => {
      if (!answer) return;
      setSectionState("training");
      if (answer === "added") setLibraryVersion((value) => value + 1); else toast.message(ROUTINE_LINK_ANSWERS[answer]);
    });
  }, [signedIn]);
  const [progressTab, setProgressTab] = useState<"evolution" | "photos" | "scan">("evolution");
  // Tras un scan, «Físico» vuelve a pedir las fotos (como la app).
  const [photosVersion, setPhotosVersion] = useState(0);
  // «Scan» se monta la primera vez que se abre y queda oculto en las otras pestañas, como la app
  // (`scanMounted` en ProgressScreen.swift): conserva las fotos elegidas, el análisis en curso y el resultado.
  const [scanMounted, setScanMounted] = useState(false);
  useEffect(() => {
    if (section !== "progress") setScanMounted(false);
    else if (progressTab === "scan") setScanMounted(true);
  }, [section, progressTab]);
  const [completedThisWeek, setCompletedThisWeek] = useState(cached?.completedThisWeek ?? 0);
  const [completedDays, setCompletedDays] = useState<string[]>(cached?.completedDays ?? []);
  const [completedTodayDays, setCompletedTodayDays] = useState<string[]>(cached?.completedTodayDays ?? []);
  const [completedToday, setCompletedToday] = useState(cached?.completedToday ?? false);
  // Tu nivel por músculo, al día para tus amigos sin abrir Progreso.
  const ownId = user?.id;
  const trainedStamp = completedTodayDays.join(",");
  useEffect(() => { if (ownId) void syncMuscleRanks(ownId, trainedStamp).catch(() => undefined); }, [ownId, trainedStamp]);
  // Días de esta semana con algo hecho (tira de Hoy) y, sin plan de nutrición legible, el objetivo
  // estimado con el onboarding (como `MacroEstimate` en la app).
  const [trainedDates, setTrainedDates] = useState<string[]>(cached?.trainedDates ?? []);
  // Qué sesiones se hicieron cada día de esta semana: la tarjeta de un día pasado en Hoy.
  const [doneByDate, setDoneByDate] = useState<Record<string, string[]>>(cached?.doneByDate ?? {});
  const [macroEstimate, setMacroEstimate] = useState<Macros | null>(cached?.macroEstimate ?? null);
  const [workoutMode, setWorkoutMode] = useState(false);
  const [autoStartWorkout, setAutoStartWorkout] = useState(false);
  const [resumeWorkout, setResumeWorkout] = useState(false);
  const [trainingDay, setTrainingDay] = useState<string | undefined>();
  /** Día pulsado en la tira de «Hoy»: abre la rutina semanal en ese día. */
  const [planFocusDay, setPlanFocusDay] = useState<string | undefined>();
  const [editorOpen, setEditorOpen] = useState(false);
  const [editorInitialDay, setEditorInitialDay] = useState<string | undefined>();
  const [freeOpen, setFreeOpen] = useState(false);
  const [restWarning, setRestWarning] = useState<{
    day: string;
    completedToday: boolean;
    nextSession?: DayPlan;
    tomorrowSession?: DayPlan;
  } | null>(null);
  /** «Nueva rutina» (`day: null`) o «Editar» de una rutina de «Mis rutinas». */
  const [routineEditor, setRoutineEditor] = useState<{ day: string | null; saved?: LibraryRoutine; copy?: boolean } | null>(null);
  /** Sube al guardar una rutina propia: su lista se vuelve a leer. */
  const [libraryVersion, setLibraryVersion] = useState(0);
  // Guardada desde el chat de un grupo: la lista se vuelve a leer.
  useEffect(() => {
    const changed = () => setLibraryVersion((value) => value + 1);
    window.addEventListener(LIBRARY_CHANGED, changed);
    return () => window.removeEventListener(LIBRARY_CHANGED, changed);
  }, []);
  const [ownRoutines, setOwnRoutines] = useState<LibraryRoutine[]>([]);
  /** La base ya guarda rutinas propias (columna `routines_json`). */
  const [libraryReady, setLibraryReady] = useState(false);
  const [communityStatus, setCommunityStatus] = useState<CommunityStatus | null>(null);
  const [sharedRoutines, setSharedRoutines] = useState<SharedRoutine[] | null>(null);
  const [routineFriends, setRoutineFriends] = useState<RoutineFriend[]>([]);
  /** Ya contestadas: una lectura en marcha no las vuelve a enseñar. */
  const answeredShares = useRef(new Set<string>());
  const showShared = useCallback((list: SharedRoutine[] | null) => setSharedRoutines(list?.filter((item) => !answeredShares.current.has(item.id)) ?? null), []);
  const [routineAsk, setRoutineAsk] = useState<RoutineAsk | null>(null);
  /** «Ver todas» en «Mis rutinas» de Hoy: Entrenar se abre con «Mis rutinas» arriba. */
  const [libraryOpen, setLibraryOpen] = useState(false);
  // Sección de Ajustes abierta: su nombre es el título grande y «Ajustes» pasa a ser el botón de volver.
  const [settingsPage, setSettingsPage] = useState<string | null>(null);
  const openSettingsPage = useCallback((page: string | null) => { setSettingsPage(page); window.scrollTo({ top: 0 }); }, []);
  /** Amigos abierto desde arriba: la flecha vuelve a la pestaña donde estabas. */
  const [friendsFrom, setFriendsFrom] = useState<MobileTab | null>(null);
  useEffect(() => { if (section !== "settings") { setSettingsPage(null); setFriendsFrom(null); } }, [section]);
  const openFriends = (id?: string) => { openFriendNext(id ?? null); setFriendsFrom(section === "settings" ? null : section); setSection("settings"); openSettingsPage("ajustes-amigos"); };
  const leaveSettingsPage = () => { if (friendsFrom && settingsPage === "ajustes-amigos") setSection(friendsFrom); else openSettingsPage(null); };
  const settingsTitle = section === "settings" && settingsPage ? SETTINGS_PAGE_TITLES[settingsPage] ?? null : null;

  const [tourOpen, setTourOpen] = useState<false | "new" | "again" | readonly HelpStep[]>(false);
  const [plusWelcome, setPlusWelcome] = useState(false);
  // Cuenta nueva: la app se enseña sola la primera vez. Al activar Plus, la bienvenida sale sola.
  useEffect(() => {
    if (!loading && !loadError && user && takeFirstTour(user.id, user.created_at)) setTourOpen("new");
  }, [loading, loadError, user]);
  // Antes de pintar: la pestaña nueva entra al cerrar la bienvenida, no antes.
  useLayoutEffect(() => {
    if (loading || loadError || campaign || !user) return;
    if (plusJustUnlocked(user.id, nutrition && consumerPlan !== "free")) setPlusWelcome(true);
  }, [loading, loadError, campaign, user, nutrition, consumerPlan]);
  // La oferta de Plus vive en Ajustes: se llega desde donde se eche en falta.
  useEffect(() => {
    const open = () => { setSection("settings"); openSettingsPage("ajustes-plan"); };
    window.addEventListener(OPEN_PLUS, open);
    return () => window.removeEventListener(OPEN_PLUS, open);
  }, [setSection, openSettingsPage]);

  // Desde Ajustes se vuelven a ver.
  useEffect(() => {
    const tour = () => setTourOpen("again");
    const plus = () => setPlusWelcome(true);
    window.addEventListener(OPEN_TOUR, tour);
    window.addEventListener(OPEN_PLUS_WELCOME, plus);
    return () => { window.removeEventListener(OPEN_TOUR, tour); window.removeEventListener(OPEN_PLUS_WELCOME, plus); };
  }, []);

  const [freePlans, setFreePlans] = useState<DayPlan[] | null>(null);
  const [trainingView, setTrainingView] = useState<"tracker" | "plan">(() => {
    const fromParam = searchParams.get("view");
    if (fromParam === "plan" || fromParam === "tracker") return fromParam;
    // Entrenar abre siempre en la rutina semanal: el tracker solo aparece al abrir una sesión.
    return "plan";
  });

  useEffect(() => {
    const sec = searchParams.get("section");
    if (sec && ["home", "training", "library", "nutrition", "chat", "progress", "settings", "resources"].includes(sec)) {
      setSectionState(sec as MobileTab);
    }
    const vw = searchParams.get("view");
    if (vw === "plan" || vw === "tracker") {
      setTrainingView(vw);
    }
    if (searchParams.get("autostart") === "true") {
      setAutoStartWorkout(true);
      setTrainingView("tracker");
      setWorkoutMode(true);
    }
  }, [searchParams]);

  const fetchDataRef = useRef<(() => Promise<void>) | null>(null);
  const fetchData = useCallback(async ({
    syncSubscription = false,
    checkAdmin = false,
  }: { syncSubscription?: boolean; checkAdmin?: boolean } = {}) => {
    if (!user) return;

    // Todo a la vez: antes iba en cadena (Stripe → perfil → onboarding → plan), cuatro viajes
    // seguidos antes de pintar. La comprobación con Stripe ya no frena la pantalla: si cambia
    // el plan, se vuelve a leer al terminar.
    const syncRequest = syncSubscription
      ? supabase.functions.invoke("check-subscription").catch(() => null)
      : null;

    const today = new Date();
    const todayDate = `${today.getFullYear()}-${String(today.getMonth() + 1).padStart(2, "0")}-${String(today.getDate()).padStart(2, "0")}`;
    const weekStart = new Date(today);
    weekStart.setDate(today.getDate() - ((today.getDay() + 6) % 7));
    const weekStartDate = `${weekStart.getFullYear()}-${String(weekStart.getMonth() + 1).padStart(2, "0")}-${String(weekStart.getDate()).padStart(2, "0")}`;

    const [profileResult, roleResult, onbResult, { data: tp }, { data: np }, todayCompletions, weeklyCompletions] = await Promise.all([
      supabase
        .from("profiles")
        .select("plan_status, payment_status, name, avatar_url, created_at, subscription_tier, subscription_status, subscription_end, stripe_payment_id")
        .eq("user_id", user.id)
        .maybeSingle(),
      checkAdmin ? supabase.rpc("has_role", { _user_id: user.id, _role: "admin" }) : Promise.resolve(null),
      supabase.from("onboarding").select("id, weight, sex, goal, availability").eq("user_id", user.id).maybeSingle(),
      supabase.from("training_plan").select("workouts_json").eq("user_id", user.id).maybeSingle(),
      supabase.from("nutrition_plan").select("macros_json, meals_json").eq("user_id", user.id).maybeSingle(),
      supabase
        .from("day_completions")
        .select("day_label")
        .eq("user_id", user.id)
        .eq("completed_at", todayDate),
      supabase
        .from("day_completions")
        .select("day_label, completed_at")
        .eq("user_id", user.id)
        .gte("completed_at", weekStartDate)
        .lte("completed_at", todayDate),
    ]);

    // Solo se envía al panel de admin desde la entrada genérica; ver su propio panel de usuario sigue permitido.
    if (roleResult?.data && !adminTrains(user.id) && !window.location.pathname.startsWith("/dashboard/user/")) {
      navigate("/admin");
      return;
    }

    if (profileResult.error || !profileResult.data) {
      // Sin perfil no se puede decidir el estado: nunca pintar "sin plan" ni
      // mandar al onboarding por un fallo de red.
      setLoadError(true);
      setLoading(false);
      return;
    }
    const profile = profileResult.data;
    if (profile) {
      setPlanStatus(profile.plan_status);
      setPaymentStatus(profile.payment_status);
      setSubscriptionTier(profile.subscription_tier || "free");
      setCoaching(hasCoaching(profile));
      // La campaña gratuita concede nutrición en el servidor (generate-plan usa
      // resolveFeatures con freeCampaign). Sin pasarla aquí, el cliente creía que
      // no había nutrición y pintaba solo macros, sin comidas.
      setNutrition(hasNutrition(profile, Date.now(), campaign));
      const plan = getConsumerPlan(profile);
      setConsumerPlan(plan);
      if (plan === "coach") {
        const { data: cp } = await supabase.rpc("get_my_consumer_plan");
        setCoachAssigned(Boolean(cp?.[0]?.coach_assigned));
      }
      setProfileName(profile.name || "");
      setProfileAvatar(profile.avatar_url || "");

      if (profile.plan_status === "onboarding") {
        navigate("/onboarding-choice");
        return;
      }

      // Si faltan sus respuestas no se pueden calcular calorías ni macros: las pedimos antes de seguir.
      const { data: onb, error: onbError } = onbResult;
      if (onbError) {
        setLoadError(true);
        setLoading(false);
        return;
      }
      if (!onb) {
        navigate("/onboarding-choice");
        return;
      }
      const estimate = resolveNutritionPreview(onb);
      setMacroEstimate(estimate.calories && estimate.protein != null
        ? { calories: estimate.calories, protein: estimate.protein, carbs: estimate.carbs ?? 0, fats: estimate.fats ?? 0 }
        : null);

      const storedPlans = Array.isArray(tp?.workouts_json) ? tp.workouts_json as unknown as DayPlan[] : undefined;
      // Con rutinas propias guardadas (aunque no haya rutina inicial) también hay plan que pintar.
      if (profile.plan_status === "plan_ready" || (storedPlans && routineSessions(storedPlans).length > 0)) {
        const plans = storedPlans;
        if (plans) {
          setDayPlans(plans);
          try { localStorage.setItem(`autopilot_cached_routine_${user.id}`, JSON.stringify(plans)); } catch { /* sin espacio */ }
        }
        const scheduledDays = new Set((plans || []).map((plan) => plan.day));
        if (todayCompletions.error) {
          toast.error("No se pudo cargar el resumen de hoy.");
        } else {
          const todayDays = new Set(
            (todayCompletions.data || [])
              .map((row) => row.day_label)
              .filter((day): day is string => Boolean(day && scheduledDays.has(day))),
          );
          setCompletedTodayDays([...todayDays]);
          setCompletedToday(Boolean(todayCompletions.data?.length));
        }
        if (weeklyCompletions.error) {
          toast.error("No se pudo cargar el resumen de esta semana.");
        } else {
          const days = new Set(
            (weeklyCompletions.data || [])
              .map((row) => row.day_label)
              .filter((day): day is string => Boolean(day && scheduledDays.has(day))),
          );
          setCompletedThisWeek(days.size);
          setCompletedDays([...days]);
          setTrainedDates([...new Set((weeklyCompletions.data || []).map((row) => row.completed_at).filter((date): date is string => Boolean(date)))]);
          const byDate: Record<string, string[]> = {};
          for (const row of weeklyCompletions.data || []) {
            if (row.completed_at && row.day_label) byDate[row.completed_at] = [...(byDate[row.completed_at] ?? []), row.day_label];
          }
          setDoneByDate(byDate);
        }
        if (np) {
          setMacros(parseMacroTargets(np.macros_json));
          setMeals(np.meals_json as unknown as Meal[]);
        }
      }
    }
    lastFetchRef.current = Date.now();
    setLoadError(false);
    setLoading(false);
    // Si Stripe cambió el plan mientras se pintaba, se relee una vez (sin volver a Stripe).
    const seenTier = profile.subscription_tier || "free";
    const seenPaid = profile.payment_status === "paid";
    void syncRequest?.then((res) => {
      const sync = res?.data as { tier?: string; subscribed?: boolean } | null | undefined;
      if (!sync?.tier) return;
      if (sync.tier !== seenTier || Boolean(sync.subscribed) !== seenPaid) void fetchDataRef.current?.();
    });
  }, [user, navigate, campaign]);
  useEffect(() => { fetchDataRef.current = fetchData; }, [fetchData]);

  // Lo bueno del panel se guarda para abrirlo al instante la próxima vez.
  useEffect(() => {
    if (!user || loading || loadError || planStatus !== "plan_ready") return;
    writeScreen<DashboardSnapshot>(user.id, "dashboard", {
      profileName, profileAvatar, planStatus, paymentStatus, coaching, consumerPlan,
      coachAssigned, nutrition, subscriptionTier, dayPlans, macros, meals,
      completedThisWeek, completedDays, completedTodayDays, completedToday, trainedDates, doneByDate, macroEstimate,
    });
  }, [
    user, loading, loadError, planStatus, paymentStatus, profileName, profileAvatar, coaching,
    consumerPlan, coachAssigned, nutrition, subscriptionTier, dayPlans, macros, meals,
    completedThisWeek, completedDays, completedTodayDays, completedToday, trainedDates, doneByDate, macroEstimate,
  ]);

  useEffect(() => {
    if (!user) return;
    // Sin cobertura en la sala: enseña la última rutina guardada mientras llega la red.
    try {
      const cached = localStorage.getItem(`autopilot_cached_routine_${user.id}`);
      if (cached) setDayPlans(JSON.parse(cached) as DayPlan[]);
    } catch { /* caché corrupta: se ignora */ }
    void fetchData({ syncSubscription: true, checkAdmin: true });

    const refreshTrainingPlan = async () => {
      const { data } = await supabase
        .from("training_plan")
        .select("workouts_json")
        .eq("user_id", user.id)
        .maybeSingle();
      if (data) setDayPlans(data.workouts_json as unknown as DayPlan[]);
    };
    const refreshNutritionPlan = async () => {
      const { data } = await supabase
        .from("nutrition_plan")
        .select("macros_json, meals_json")
        .eq("user_id", user.id)
        .maybeSingle();
      if (data) {
        setMacros(parseMacroTargets(data.macros_json));
        setMeals(data.meals_json as unknown as Meal[]);
      }
    };
    const onNutritionUpdated = () => { void refreshNutritionPlan(); };
    window.addEventListener("autopilot:nutrition-plan-updated", onNutritionUpdated);

    const channel = supabase
      .channel(`dashboard-${user.id}`)
      .on("postgres_changes", { event: "*", schema: "public", table: "profiles", filter: `user_id=eq.${user.id}` }, () => { void fetchData(); })
      .on("postgres_changes", { event: "*", schema: "public", table: "training_plan", filter: `user_id=eq.${user.id}` }, () => { void refreshTrainingPlan(); })
      .on("postgres_changes", { event: "*", schema: "public", table: "nutrition_plan", filter: `user_id=eq.${user.id}` }, () => { void refreshNutritionPlan(); })
      // Completar una sesión (o marcarla/desmarcarla) debe refrescar Hoy.
      .on("postgres_changes", { event: "*", schema: "public", table: "day_completions", filter: `user_id=eq.${user.id}` }, () => { void fetchData(); })
      .subscribe();

    const onFocus = () => {
      if (document.visibilityState === "visible") void fetchData({ syncSubscription: true });
    };
    window.addEventListener("focus", onFocus);

    return () => {
      void supabase.removeChannel(channel);
      window.removeEventListener("focus", onFocus);
      window.removeEventListener("autopilot:nutrition-plan-updated", onNutritionUpdated);
    };
  }, [user, fetchData]);

  // Con Hoy pintado y el navegador libre se descargan las demás pestañas: el primer toque en
  // Entrenar, Nutrición o Progreso abre al momento, sin el círculo de carga. Con ahorro de datos, no.
  useEffect(() => {
    if (loading) return;
    if ((navigator as Navigator & { connection?: { saveData?: boolean } }).connection?.saveData) return;
    const warm = () => {
      void Promise.allSettled([
        import("@/app/components/dashboard/TrainingPlanView"),
        import("@/app/components/dashboard/WorkoutTracker"),
        import("@/app/components/dashboard/MealsList"),
        import("@/app/components/ProgressCharts"),
        import("@/app/components/dashboard/WorkoutProgress"),
        import("@/app/components/dashboard/ProgressPhotos"),
        import("@/app/components/library/ExerciseLibrarySheet"),
      ]);
    };
    // Safari no tiene requestIdleCallback: allí basta con un momento tras pintar.
    if (typeof window.requestIdleCallback === "function") {
      const id = window.requestIdleCallback(warm, { timeout: 3000 });
      return () => window.cancelIdleCallback(id);
    }
    const id = window.setTimeout(warm, 1200);
    return () => window.clearTimeout(id);
  }, [loading]);

  // Al volver a Hoy, refrescamos como mucho cada 30 s para no mostrar datos viejos.
  useEffect(() => {
    if (section !== "home") return;
    if (Date.now() - lastFetchRef.current < 30_000) return;
    void fetchData();
  }, [section, fetchData]);

  // Por defecto Plus: es el plan que queremos vender primero. Coach es una elección explícita.
  const handleCompletePayment = async (plan: "training" | "full" | "transform" = "training") => {
    // App Store §3.1.1: en iOS no se inicia ningún checkout, aunque algún
    // componente futuro olvide su propio guard.
    if (campaign || isIOSNative()) return;
    try {
      track("checkout_start", { plan, source: "dashboard" });
      const { data: checkoutData, error: checkoutError } = await supabase.functions.invoke("create-checkout", {
        body: { referral_code: "", plan },
      });
      if (checkoutError || !checkoutData?.url) {
        // Invoke devuelve el código del error en el cuerpo HTTP, no en data.
        const issue = await describeCheckoutError(checkoutError, checkoutData);
        toast.error(issue.message, { duration: issue.retryable ? 6000 : 9000 });
        return;
      }
      window.location.href = checkoutData.url;
    } catch {
      toast.error("Error al iniciar el pago. Inténtalo de nuevo.");
    }
  };

  // La navegación y los enlaces antiguos respetan el mismo alcance del lanzamiento.
  const hideChat = !DASHBOARD_CHAT_ENABLED || (consumerPlan !== "plus" && consumerPlan !== "coach");
  useEffect(() => {
    if (!loading && hideChat && section === "chat") setSection("home");
  }, [loading, hideChat, section, setSection]);

  // Recalcular nutrición cuando cambie la campaña o se actualice el perfil.
  // OJO: este efecto tiene que estar aquí arriba, antes de los `return` de carga/error.
  // Cuando estaba después, el primer render (loading) no lo ejecutaba y el segundo sí:
  // React lanzaba «Rendered more hooks than during the previous render» y el Dashboard
  // se quedaba en blanco justo después de iniciar sesión.
  useEffect(() => {
    if (!user || planStatus !== "plan_ready") return;
    const recalculate = async () => {
      const { data: profile } = await supabase
        .from("profiles")
        .select("payment_status, subscription_tier, subscription_status, subscription_end, stripe_payment_id")
        .eq("user_id", user.id)
        .maybeSingle();

      if (profile) {
        const hasNutr = hasNutrition(profile, Date.now(), campaign);
        setNutrition(hasNutr);
      }
    };
    void recalculate();
  }, [campaign, user, planStatus]);

  // Al abrir con un entreno de hoy en marcha se entra directo a él: a eso se viene. Una vez por apertura.
  useEffect(() => {
    if (loading || !user || openedOngoing) return;
    openedOngoing = true;
    const asked = searchParams.get("section");
    const draft = asked && asked !== "home" && asked !== "training" ? null : readActiveWorkout(user.id);
    if (!draft || !isActiveWorkoutToday(draft)) return;
    setFreePlans([draft.plan]);
    setTrainingDay(draft.plan.day);
    setResumeWorkout(true);
    setAutoStartWorkout(false);
    setTrainingView("tracker");
    setWorkoutMode(true);
    setSectionState("training");
  }, [loading, user, searchParams]);

  const handleSignOut = async () => {
    sessionStorage.removeItem("autopilot_section");
    await signOut();
    navigate("/login", { replace: true });
  };

  if (loading) {
    return (
      <div className="flex min-h-dvh items-center justify-center bg-background">
        <Spinner size="lg" />
      </div>
    );
  }

  if (loadError) {
    return (
      <div className="flex min-h-dvh items-center justify-center bg-background px-6">
        <div className="w-full max-w-sm space-y-3 text-center">
          <p className="type-title2">No pudimos cargar tu panel</p>
          <p className="type-subhead text-muted-foreground">
            No hemos cambiado nada. Comprueba la conexión y vuelve a intentarlo.
          </p>
          <Button className="w-full" onClick={() => { setLoadError(false); setLoading(true); void fetchData({ syncSubscription: true, checkAdmin: true }); }}>
            Reintentar
          </Button>
          <Button variant="plain" className="w-full" onClick={() => void handleSignOut()}>
            Cerrar sesión
          </Button>
        </div>
      </div>
    );
  }

  // Hay plan si está listo o si ya hay sesiones guardadas (p. ej. una rutina creada antes de la inicial).
  const hasPlan = planStatus === "plan_ready" || routineSessions(dayPlans).length > 0;
  const routineLimit = !canAddRoutine(dayPlans);

  /**
   * Rutinas propias: el cambio se aplica sobre el plan guardado y se guarda en `training_plan`
   * (sin fila, se crea con la rutina). Lo que no cabe se dice; nunca falla en silencio.
   */
  const commitRoutine = async (change: (plans: DayPlan[]) => RoutineChange, done: string): Promise<RoutineCommit> => {
    if (!user) return { ok: false, reason: "error" };
    const result = await commitRoutineChange(supabase as unknown as Parameters<typeof commitRoutineChange>[0], user.id, change);
    if (result.ok) {
      setDayPlans(result.plans);
      try { localStorage.setItem(`autopilot_cached_routine_${user.id}`, JSON.stringify(result.plans)); } catch { /* sin espacio */ }
      void hapticTap();
      toast.success(done);
    } else if ("reason" in result && result.reason === "limit") {
      toast.message(`${SESSION_LIMIT_MESSAGE}.`);
    } else {
      toast.error("No se pudo guardar. Comprueba la conexión e inténtalo de nuevo.");
    }
    return result;
  };

  const isTransform = subscriptionTier === "transform";
  const isFull = subscriptionTier === "full";
  const canRequestVideoCall = isTransform || isFull;

  /** Genera macros y comidas con los datos ya guardados (`sync-nutrition-macros`). */
  const prepareNutrition = async () => {
    if (preparingNutrition) return;
    setPreparingNutrition(true);
    try {
      const { data, error } = await supabase.functions.invoke("sync-nutrition-macros");
      if (error) throw error;
      if (data?.updated) {
        window.dispatchEvent(new Event("autopilot:nutrition-plan-updated"));
        await fetchData();
        toast.success("Tu nutrición está lista");
        return;
      }
      if (data?.reason === "no_weight") {
        toast.error("Añade tu peso en Ajustes para calcular tus macros.");
        return;
      }
      toast.error("No se ha podido preparar la nutrición. Inténtalo de nuevo.");
    } catch {
      toast.error("No se ha podido preparar la nutrición. Revisa tu conexión.");
    } finally {
      setPreparingNutrition(false);
    }
  };

  const requestVideoCall = async () => {
    if (!user) return;
    const { error } = await supabase.from("chat_messages").insert({
      conversation_user_id: user.id,
      sender_id: user.id,
      content: "Hola 👋 Me gustaría agendar una videollamada por Google Meet. ¿Qué horarios tienes disponibles esta semana?",
    });
    if (error) {
      toast.error("No se pudo enviar la solicitud");
      return;
    }
    toast.success("Solicitud enviada. Tu entrenador te enviará un enlace de Google Meet por el chat.");
  };

  const SECTION_LABELS: Record<MobileTab, string> = {
    home: "Hoy",
    training: "Entreno",
    library: "Ejercicios",
    nutrition: "Nutrición",
    chat: "Chat",
    settings: "Ajustes",
    progress: "Progreso",
    resources: "Recursos",
  };

  // Títulos de la barra en el móvil: cortos, los mismos que en la barra de pestañas.
  const MOBILE_TITLES: Record<MobileTab, string> = {
    home: "Hoy",
    training: "Mis rutinas",
    library: "Ejercicios",
    nutrition: "Nutrición",
    chat: "Chat",
    progress: "Progreso",
    settings: "Ajustes",
    resources: "Recursos",
  };
  // En Hoy el título grande es el saludo de HomeOverview: la barra solo muestra "Hoy" al pasarlo.
  const LARGE_TITLE_TABS: MobileTab[] = ["training", "library", "nutrition", "chat", "progress", "settings", "resources"];
  // En el móvil la conversación ocupa justo el alto que queda bajo el título, con el campo de texto a la vista.
  const chatFills = isMobile && consumerPlan === "coach" && coachAssigned;
  // Ayuda de la sección: en escritorio va junto al título de la barra.
  const prepareRoutine = async () => {
    void hapticTap();
    setPreparingRoutine(true);
    try {
      const { data, error } = await generatePlanGuarded(supabase, { user_id: user?.id }, { userId: user?.id });
      if (error || (!data?.success && !data?.protected)) throw new Error("generation_failed");
      await fetchData();
    } catch {
      toast.error("No se ha podido preparar la rutina. Vuelve a intentarlo.");
    } finally {
      setPreparingRoutine(false);
    }
  };

  /** Entrenar desde Hoy: la rutina con lo hecho esta semana. */
  const openTraining = () => {
    setAutoStartWorkout(false);
    setTrainingView("plan");
    setPlanFocusDay(undefined);
    setSection("training");
  };

  /** El descanso por día solo avisa antes de abrir un entreno vacío; no cambia el plan guardado. */
  const openFreeWorkout = () => {
    const day = todayRoutineDay();
    if (isScheduledRestDay(dayPlans, day)) {
      const sessions = routineSessions(dayPlans);
      const tomorrow = nextRoutineDay(day);
      setRestWarning({
        day,
        completedToday,
        nextSession: nextPendingSession(sessions, completedDays) ?? undefined,
        tomorrowSession: tomorrow ? dayPlans.find((session) =>
          session.day === tomorrow
          && (session.type === "actividad" || (session.type === "gimnasio" && (session.exercises?.length ?? 0) > 0)),
        ) : undefined,
      });
      return;
    }
    setFreeOpen(true);
  };

  /** Abre el entreno de una sesión: la siguiente pendiente, no la del día de la semana. */
  const startSession = (day: string) => {
    setResumeWorkout(false);
    setFreePlans(null);
    setTrainingDay(day);
    setTrainingView("tracker");
    setAutoStartWorkout(true);
    setWorkoutMode(true);
    setSection("training");
  };
  const todaySession = completedToday ? undefined : nextPendingSession(routineSessions(dayPlans), completedDays);

  /** Arriba, siempre lo mismo: la racha (en Progreso la dicen los logros), tus amigos, la pregunta y tu foto. */
  const helpChat = user && (
    <Suspense fallback={<span className="h-11 w-[88px]" />}>
      <FriendsButton userId={user.id} onOpenPage={openFriends} />
      <HelpChat hasPlus={nutrition} onShow={(steps) => { window.scrollTo({ top: 0 }); setTourOpen(steps.some((step) => step.title === "*") ? "again" : steps); }} />
    </Suspense>
  );
  const streakHeader = user && (section === "home" || section === "training" || section === "nutrition" || section === "progress")
    && <StreakFlame userId={user.id} trainedDates={trainedDates} plans={dayPlans} />;

  /** La frase que recibe en cada pestaña; en Hoy la lleva `HomeOverview`. */
  const greetingHeader = (!settingsTitle || !isMobile) && (section === "training" || section === "progress" || section === "nutrition" || section === "settings")
    ? <GreetingHeader greeting={screenGreeting(section)} />
    : null;

  /** Reabre el entreno a medias guardado en el borrador local (barra flotante y tarjeta de Hoy). */
  const resumeFromDraft = () => {
    if (!user) return;
    const draft = readActiveWorkout(user.id);
    if (!draft) return;
    setFreePlans([draft.plan]);
    setTrainingDay(draft.plan.day);
    setResumeWorkout(true);
    setAutoStartWorkout(false);
    setTrainingView("tracker");
    setWorkoutMode(true);
    setSection("training");
  };

  const renderContent = (section: MobileTab) => (
    <>
      {!coaching && !hasPlan && section === "training" && (
        <div className="flex w-full flex-1 flex-col">
          <EmptyState
            className="flex-1"
            icon={Dumbbell}
            title="Prepara tu rutina inicial gratis"
            description="Te la preparamos en unos segundos."
          />
          <div className="flex w-full flex-col gap-2 md:mx-auto md:max-w-sm">
            <Button size="lg" className="w-full" disabled={preparingRoutine} onClick={() => void prepareRoutine()}>
              {preparingRoutine ? "Preparando…" : "Preparar mi rutina gratis"}
            </Button>
            {/* O la tuya desde cero: se guarda en tu plan como cualquier rutina propia. */}
            <Button type="button" variant="secondary" size="lg" className="w-full" onClick={() => { void hapticTap(); setRoutineEditor({ day: null }); }}>
              Nueva rutina
            </Button>
          </div>
        </div>
      )}
      {!campaign && !coaching && section === "nutrition" && user && (
        // Los macros son gratis (estimados con los datos del onboarding); las comidas son Plus.
        // Igual que el nativo: BasicNutrition muestra los macros y lo de Plus en una sola fila.
        <BasicNutrition userId={user.id} onEdit={() => setSection("settings")} onUpgrade={() => void handleCompletePayment("training")} />
      )}

      {/* Chat reservado para una versión futura; el alcance también controla su navegación. */}
      {!hideChat && section === "chat" && consumerPlan !== "coach" && (
        <div className="w-full">
          {user && (
            <Suspense fallback={<SectionFallback />}>
              <Chat
                conversationUserId={user.id}
                layout="panel"
              />
            </Suspense>
          )}
        </div>
      )}

      {coaching && planStatus === "plan_pending" && (section === "home" || section === "training") && (
        <EmptyState
          className="flex-1"
          icon={Clock}
          title="Tu plan se está creando"
          description={`No tienes que hacer nada: tu entrenador está preparando tu entrenamiento${nutrition ? " y tu nutrición" : ""} con los datos que nos has dado.`}
          action={<p className="type-footnote text-muted-foreground">Recibirás una notificación en menos de 48h.</p>}
        />
      )}

      {section === "home" && (hasPlan || !coaching) && (
        // Hoy llena la pantalla: HomeOverview reparte el alto y lo demás va debajo, en la misma
        // columna centrada que el iPhone (también en la web ancha).
        <div className="mx-auto flex w-full max-w-[680px] lg:max-w-none flex-1 flex-col gap-3">
          <HomeOverview
            userId={user?.id}
            hasPlan={hasPlan}
            preparingRoutine={preparingRoutine}
            onPrepareRoutine={() => void prepareRoutine()}
            meals={meals}
            nutrition={nutrition || campaign}
            dayPlans={dayPlans}
            onNavigate={(s) => {
              setAutoStartWorkout(false);
              setSection(s as MobileTab);
            }}
            // «Ver plan» y la cifra de Sesiones: Entrenar, con la rutina y lo hecho esta semana.
            onOpenPlan={() => openTraining()}
            onOpenScan={() => { setSection("progress"); setProgressTab("photos"); window.scrollTo({ top: 0 }); }}
            onUpgrade={plans.plus && !campaign && !isIOSNative() && consumerPlan === "free" && !nutrition ? () => handleCompletePayment("training") : undefined}
            onEditRoutine={() => setEditorOpen(true)}
            onStartWorkout={startSession}
            onCompleteActivity={async (day) => {
              if (!user) return false;
              const { error } = await supabase.from("day_completions").upsert({
                user_id: user.id,
                day_label: day,
                completed_at: localDateKey(),
                rpe: null,
              });
              if (error) {
                toast.error("No se pudo marcar la actividad. Inténtalo de nuevo.");
                return false;
              }
              void hapticTap();
              void fetchData();
              return true;
            }}
            onResumeWorkout={resumeFromDraft}
            profileName={profileName}
            macros={macros ?? macroEstimate}
            completedThisWeek={completedThisWeek}
            completedDays={completedDays}
            completedToday={completedToday}
            trainedDates={trainedDates}
            doneByDate={doneByDate}
          />
          {/* Hoy es solo el día: la sesión, sus cifras y nada más (Plus se ofrece en Nutrición y en Ajustes).
              El ciclo de un plan antiguo con entrenador solo aparece a quien lo tiene. */}
          {!campaign && coaching && user && <RenewalFlow userId={user.id} subscriptionTier={subscriptionTier} />}
        </div>
      )}

      {hasPlan && section === "training" && user && (
        // Entrenar es la rutina semanal; el tracker solo se abre al empezar una sesión.
        <div className="w-full min-w-0">
          <Suspense fallback={<SectionFallback />}>
              {trainingView === "plan" && !workoutMode && !autoStartWorkout ? (
                <TrainingPlanView advice={nutrition || campaign} userId={user.id} onTemplateApplied={(next) => {
                  setDayPlans(next);
                  try { localStorage.setItem(`autopilot_cached_routine_${user.id}`, JSON.stringify(next)); } catch { /* sin espacio */ }
                }} dayPlans={dayPlans} initialDay={planFocusDay} doneThisWeek={completedDays} doneToday={completedTodayDays} resumableDay={readActiveWorkout(user.id)?.plan.day}
                // Cabecera de Entrenar: el modo en una frase (lo pinta la vista), «Entrenar sin rutina» y «Ejercicios»
                // en píldoras tranquilas y «Editar» junto a «Esta semana».
                onEmptyWorkout={openFreeWorkout}
                onOpenLibrary={() => setLibraryOpen(true)}
                onNewRoutine={() => setRoutineEditor({ day: null })}
                onEditPlan={() => setEditorOpen(true)}
                own={ownRoutines}
                onLibraryChange={() => setLibraryVersion((value) => value + 1)}
                shared={sharedRoutines}
                friends={routineFriends}
                onShared={keepShared}
                onEditOwn={(saved) => setRoutineEditor({ day: null, saved })}
                community={communityStatus}
                onAskOwn={setRoutineAsk}
                onSaveWeek={libraryReady ? async (name, days) => {
                  const client = supabase as unknown as Parameters<typeof fetchLibrary>[0];
                  const twin = twinRoutine(ownRoutines, days);
                  if (twin) { toast.message(twinMessage(twin.name)); return; }
                  const library = await fetchLibrary(client, user.id);
                  // Con su misma clave si la tiene: pasa a ser tuya sin salir repetida.
                  const routine = routineFromWeek(days, name, days.find((day) => day.routine_id)?.routine_id || crypto.randomUUID());
                  if (!routine) { toast.message("No tiene sesiones de gimnasio que guardar."); return; }
                  if (!library.available || !(await saveLibrary(client, user.id, [...library.routines, routine]))) { toast.error("No se pudo guardar. Inténtalo de nuevo."); return; }
                  toast.success(`«${name}» está en Mis rutinas`);
                  setLibraryVersion((value) => value + 1);
                } : undefined}
                // Una copia es para cambiarla: se abre en el editor y se guarda cuando ya es distinta.
                onDuplicateOwn={(routine) => {
                  const id = crypto.randomUUID(), name = copyName(routine.name);
                  setRoutineEditor({ day: null, copy: true, saved: { id, name, sessions: routine.sessions.map((session) => ({ ...session, routine_id: id, routine_name: name })) } });
                }}
                routines={(
                  <RoutineLibrary userId={user.id} refresh={libraryVersion} asking={routineAsk} onAsk={setRoutineAsk} onLibrary={(routines, available) => { setOwnRoutines(routines); setLibraryReady(available); }} onCommunity={setCommunityStatus} onShared={showShared} friends={routineFriends} onFriends={setRoutineFriends} plans={dayPlans}
                    onApplied={(next) => {
                      setDayPlans(next);
                      try { localStorage.setItem(`autopilot_cached_routine_${user.id}`, JSON.stringify(next)); } catch { /* sin espacio */ }
                    }} />
                )} onOpenWorkout={(day) => {
                  // Una sesión tuya que no está en la semana se entrena con su propia clave, sin tocar el plan.
                  const own = dayPlans.some((plan) => plan.day === day) ? undefined : ownRoutines.flatMap(ownSessions).find((plan) => plan.day === day);
                  const resuming = readActiveWorkout(user.id)?.plan.day === day;
                  setFreePlans(own ? [own] : null);
                  setResumeWorkout(resuming);
                  // «Empezar» empieza: nada entre la rutina y el entreno.
                  setAutoStartWorkout(!resuming);
                  setTrainingDay(day);
                  setTrainingView("tracker");
                }} onPersonalize={async (day, identity) => {
                  // Solo cambia el nombre y el icono de esa sesión; el modo del plan no cambia.
                  const next = withSessionIdentity(dayPlans, day, identity);
                  const { error } = await supabase.from("training_plan")
                    .update({ workouts_json: next as unknown as Json, updated_at: new Date().toISOString() })
                    .eq("user_id", user.id);
                  if (error) { toast.error("No se pudo guardar. Inténtalo de nuevo."); return false; }
                  void hapticTap();
                  setDayPlans(next);
                  try { localStorage.setItem(`autopilot_cached_routine_${user.id}`, JSON.stringify(next)); } catch { /* sin espacio */ }
                  return true;
                }} />
              ) : (
                <WorkoutTracker
                  advice={nutrition || campaign}
                  key={`${resumeWorkout ? "resume" : "new"}-${freePlans ? "free" : "plan"}`}
                  userId={user.id}
                  dayPlans={freePlans ?? dayPlans}
                  initialDay={trainingDay}
                  autoStart={autoStartWorkout}
                  resume={resumeWorkout}
                  onAutoStartConsumed={() => setAutoStartWorkout(false)}
                  onSessionModeChange={(active) => {
                    setWorkoutMode(active);
                    // Al terminar/salir, Hoy debe reflejar el día completado.
                    if (!active) void fetchData();
                  }}
                  onCancel={() => {
                    // El tracker se abre desde Inicio; salir antes de empezar vuelve allí.
                    setWorkoutMode(false);
                    setFreePlans(null);
                    setResumeWorkout(false);
                    setAutoStartWorkout(false);
                    setTrainingView("plan");
                    setSection("home");
                  }}
                  onExit={() => {
                    setWorkoutMode(false);
                    setFreePlans(null);
                    setResumeWorkout(false);
                    setSection("home");
                    void fetchData();
                  }}
                  // Entrenar sin rutina: al terminar se puede guardar lo hecho como rutina («Mis rutinas»).
                  onSaveAsRoutine={freePlans?.some((plan) => plan.day === trainingDay && plan.routine_name === FREE_WORKOUT_NAME)
                    ? async (name, exercises) => {
                      const result = await commitRoutine((plans) => addRoutine(plans, { name, exercises }), "Rutina guardada en Mis rutinas");
                      return result.ok ? "ok" : "reason" in result && result.reason === "limit" ? "limit" : "error";
                    }
                    : undefined}
                  routineLimitReached={routineLimit}
                />
              )}
            </Suspense>
        </div>
      )}

      {/* Un plan de pago incluye nutrición: si aún no hay macros calculados no es un
          muro de pago, es que falta generarlos. Calmado y sin nombrar a nadie: solo Gratis y Plus. */}
      {!campaign && hasPlan && section === "nutrition" && coaching && !nutrition && (
        <div className="mx-auto flex w-full max-w-[680px] lg:max-w-none flex-1 flex-col">
          {consumerPlan === "coach" ? (
            // Planes antiguos: la nutrición se prepara aparte, no con el botón.
            <EmptyState
              className="flex-1"
              icon={Clock}
              title="Tu nutrición, en camino"
              description="Estamos preparando tus macros y tus comidas con tus datos."
            />
          ) : (
            <>
              <EmptyState
                className="flex-1"
                icon={Apple}
                title="Tu plan incluye nutrición"
                description="Calculamos tus macros y tus comidas del día con tu peso y tu objetivo."
              />
              <div className="flex w-full flex-col gap-2 md:flex-row md:justify-center">
                <Button size="lg" className="w-full md:w-auto" disabled={preparingNutrition} onClick={() => { void hapticTap(); void prepareNutrition(); }}>
                  {preparingNutrition ? <><Spinner size="sm" className="text-primary-foreground" label="Preparando" /> Preparando…</> : "Preparar mi nutrición"}
                </Button>
                <Button variant="plain" size="lg" className="w-full md:w-auto" onClick={() => { void hapticTap(); setSection("settings"); }}>
                  Actualizar mis datos
                </Button>
              </div>
            </>
          )}
        </div>
      )}

      {campaign && section === "nutrition" && user && !nutrition && <BasicNutrition userId={user.id} onEdit={() => setSection("settings")} onUpgrade={() => void handleCompletePayment("training")} />}
      {hasPlan && section === "nutrition" && nutrition && (
        <div className="w-full">
          <Suspense fallback={<SectionFallback />}>
            <MealsList userId={user?.id} meals={meals} macros={macros} onOpenProfile={() => setSection("settings")} onMealsGenerated={() => void fetchData()} />
          </Suspense>
        </div>
      )}

      {!hideChat && consumerPlan === "coach" && !coachAssigned && section === "chat" && <CoachPendingAssignment />}
      {!hideChat && consumerPlan === "coach" && coachAssigned && section === "chat" && (
        <div className={chatFills ? "flex min-h-0 w-full flex-1 flex-col" : "w-full"}>
          {user && (
            <Suspense fallback={<SectionFallback />}>
              <Chat
                conversationUserId={user.id}
                onRequestVideoCall={requestVideoCall}
                callLabel={paymentStatus === "unpaid" ? "Pedir llamada gratis" : "Videollamada"}
                layout={chatFills ? "fill" : "panel"}
              />
            </Suspense>
          )}
        </div>
      )}

      {section === "progress" && user && (
        <Tabs
          value={progressTab}
          onValueChange={(tab) => {
            void hapticSelection();
            setProgressTab(tab as typeof progressTab);
          }}
          className="mx-auto w-full min-w-0 max-w-[680px] lg:max-w-none space-y-4"
        >
          {/* Dos preguntas: cuánto levantas y cómo está tu cuerpo. El escáner se abre desde Cuerpo. */}
          {progressTab === "scan" ? (
            // El escáner sigue dentro de Cuerpo (como la app): tocar cualquiera de las dos sale de él.
            <Tabs value="photos">
              <TabsList aria-label="Tu progreso" className="flex h-11 w-full lg:max-w-[420px]">
                {([["evolution", "Fuerza"], ["photos", "Cuerpo"]] as const).map(([value, label]) => (
                  <TabsTrigger key={value} value={value} aria-controls={undefined} onClick={() => { void hapticSelection(); setProgressTab(value); }}>{label}</TabsTrigger>
                ))}
              </TabsList>
            </Tabs>
          ) : (
            <TabsList aria-label="Tu progreso" className="mb-4 flex h-11 w-full lg:max-w-[420px]">
              {([["evolution", "Fuerza"], ["photos", "Cuerpo"]] as const).map(([value, label]) => (
                <TabsTrigger key={value} value={value}>{label}</TabsTrigger>
              ))}
            </TabsList>
          )}
          {/* Deslizar a los lados cambia de sección, como las páginas nativas. */}
          <div
            onTouchStart={(e) => {
              const t = e.touches[0];
              (e.currentTarget as HTMLDivElement).dataset.sx = String(t.clientX);
              (e.currentTarget as HTMLDivElement).dataset.sy = String(t.clientY);
            }}
            onTouchEnd={(e) => {
              const el = e.currentTarget as HTMLDivElement;
              const t = e.changedTouches[0];
              const dx = t.clientX - Number(el.dataset.sx ?? t.clientX);
              const dy = t.clientY - Number(el.dataset.sy ?? t.clientY);
              if (Math.abs(dx) < 70 || Math.abs(dx) < Math.abs(dy) * 2) return;
              if ((e.target as HTMLElement).closest("[data-no-swipe], .recharts-wrapper, input, [role=slider]")) return;
              if (progressTab === "scan") return;
              const order = ["evolution", "photos"] as const;
              const i = order.indexOf(progressTab as (typeof order)[number]);
              const next = order[i + (dx < 0 ? 1 : -1)];
              if (!next) return;
              void hapticSelection();
              setProgressTab(next as typeof progressTab);
            }}
            className="touch-pan-y"
          >
          <Suspense fallback={<SectionFallback />}>
            <TabsContent
              value="evolution"
              forceMount
              tabIndex={-1}
              className="mt-0 flex min-h-[420px] flex-col data-[state=inactive]:hidden lg:min-h-0 lg:h-[calc(100dvh-10rem)] md:h-[calc(100dvh-12rem)] md:overflow-hidden"
            >
              <WorkoutProgress userId={user.id} compact onGoTrain={() => setSection("training")} />
            </TabsContent>
            <TabsContent value="photos" forceMount tabIndex={-1} className="mt-0 data-[state=inactive]:hidden">
              <ProgressPhotos key={photosVersion} userId={user.id} onGoScan={() => setProgressTab("scan")} />
            </TabsContent>
            <TabsContent value="scan" forceMount tabIndex={-1} className="mt-0 data-[state=inactive]:hidden">
              {/* Igual que la app (iPhone/Mac): el escáner público de la landing es otra pantalla. */}
              {(scanMounted || progressTab === "scan") && <ProgressScan
                onCancel={() => { void hapticSelection(); setProgressTab("photos"); }}
                onScanned={() => setPhotosVersion((v) => v + 1)}
                onPlanApplied={() => { void fetchDataRef.current?.(); }}
              />}
            </TabsContent>
          </Suspense>
          </div>
        </Tabs>
      )}

      {section === "settings" && (
        <div className="mx-auto w-full max-w-[680px] lg:max-w-none"><SettingsPanel kcal={(macros ?? macroEstimate)?.calories ?? null} onUpgrade={(plan) => handleCompletePayment(plan)} page={settingsPage} onPageChange={openSettingsPage} /></div>
      )}

      {section === "resources" && (
        <Suspense fallback={<SectionFallback />}><Recursos embedded /></Suspense>
      )}

      {section === "library" && user && (
        <Suspense fallback={<SectionFallback />}><ExerciseLibraryPage userId={user.id} /></Suspense>
      )}
    </>
  );

  // Hojas compartidas (editor, biblioteca, entreno vacío): una sola vez, no una por pestaña
  // visitada; antes se abrían duplicadas si se pulsaban desde Hoy tras visitar otras pestañas.
  // Una rutina propia guardada se edita como está en tu semana si es la aplicada (lleva tus últimos cambios).
  const savedRoutine = routineEditor?.saved ?? null;
  const savedInPlan = savedRoutine ? dayPlans.filter((plan) => plan.type === "gimnasio" && plan.routine_id === savedRoutine.id) : [];
  const savedSessions = savedInPlan.length ? savedInPlan : savedRoutine?.sessions ?? [];
  const editedRoutine = savedRoutine ? savedSessions[0] ?? null
    : routineEditor?.day ? dayPlans.find((plan) => plan.day === routineEditor.day) ?? null : null;
  /** Lo que te pasa un amigo: desaparece al tocar y, si la guardas, ya está en tu lista. */
  const keepShared = async (routine: SharedRoutine, keep: boolean) => {
    if (!user) return;
    const client = supabase as unknown as Parameters<typeof fetchLibrary>[0];
    const before = sharedRoutines, mine = ownRoutines;
    answeredShares.current.add(routine.id);
    setSharedRoutines((list) => list?.filter((item) => item.id !== routine.id) ?? null);
    const shares = supabase as unknown as Parameters<typeof dismissShared>[0];
    const twin = keep ? twinRoutine(ownRoutines, routine.days) : null;
    if (keep) {
      if (twin) toast.message(twinMessage(twin.name));
      else {
        const saved: LibraryRoutine = { id: routine.id, name: routine.name, sessions: routine.days.map((day) => ({ ...day, routine_id: routine.id, routine_name: routine.name, custom: true, ...(routine.cover_url ? { cover_url: routine.cover_url } : {}) })) };
        setOwnRoutines([...mine, saved]);
        const library = await fetchLibrary(client, user.id);
        if (!library.available || !(await saveLibrary(client, user.id, [...library.routines, saved]))) {
          answeredShares.current.delete(routine.id);
          setOwnRoutines(mine); setSharedRoutines(before);
          toast.error("No se pudo guardar. Inténtalo de nuevo.");
          return;
        }
      }
    }
    await (keep ? acceptShared(shares, routine.id, twin?.id ?? routine.id) : dismissShared(shares, routine.id));
    if (keep) setLibraryVersion((value) => value + 1);
  };
  /** Rutina nueva o guardada: vive en tus rutinas; en la semana solo entra si ya estaba aplicada o si no tenías plan. */
  const saveOwnRoutine = async (draft: Parameters<typeof routineFromDraft>[1]): Promise<boolean | null> => {
    if (!user) return false;
    const client = supabase as unknown as Parameters<typeof fetchLibrary>[0];
    const library = await fetchLibrary(client, user.id);
    if (!library.available) return null;
    const routine = routineFromDraft(savedRoutine?.id ?? crypto.randomUUID(), draft);
    const setPlan = (plans: DayPlan[]) => {
      setDayPlans(plans);
      try { localStorage.setItem(`autopilot_cached_routine_${user.id}`, JSON.stringify(plans)); } catch { /* sin espacio */ }
    };
    const failed = () => { toast.error("No se pudo guardar. Comprueba la conexión e inténtalo de nuevo."); return false; };
    if (!savedRoutine && routineSessions(dayPlans).length === 0) {
      const applied = await applyLibraryRoutine(client, user.id, routine);
      if (!applied) return failed();
      setPlan(applied);
    }
    const known = library.routines.some((item) => item.id === routine.id);
    if (!(await saveLibrary(client, user.id, known ? library.routines.map((item) => (item.id === routine.id ? routine : item)) : [...library.routines, routine]))) return failed();
    if (savedInPlan.length) {
      const result = await commitRoutine((plans) => {
        const next = replaceInPlan(plans, routine);
        return next ? { ok: true, plans: next, day: routine.sessions[0].day } : { ok: false, reason: "limit" };
      }, "Rutina guardada");
      setLibraryVersion((value) => value + 1);
      return result.ok;
    }
    setLibraryVersion((value) => value + 1);
    toast.success(savedRoutine && !routineEditor?.copy ? "Rutina guardada" : "Rutina creada en Mis rutinas");
    return true;
  };
  const sharedSheets = (
    <>
      {user && (
        <Suspense fallback={null}>
          <PlanEditor
            open={editorOpen}
            onOpenChange={(open) => {
              setEditorOpen(open);
              if (!open) setEditorInitialDay(undefined);
            }}
            userId={user.id}
            dayPlans={dayPlans}
            initialDay={editorInitialDay}
            onSaved={(p) => { setDayPlans(p); setTrainingView("plan"); }}
          />
          <ScheduledRestWarning
            open={restWarning !== null}
            day={restWarning?.day ?? todayRoutineDay()}
            completedToday={restWarning?.completedToday ?? false}
            nextSession={restWarning?.nextSession}
            tomorrowSession={restWarning?.tomorrowSession}
            onOpenChange={(open) => { if (!open) setRestWarning(null); }}
            onContinue={() => {
              setRestWarning(null);
              window.setTimeout(() => setFreeOpen(true), 250);
            }}
            onEditPlan={() => {
              setEditorInitialDay(restWarning?.day ?? todayRoutineDay());
              setRestWarning(null);
              window.setTimeout(() => setEditorOpen(true), 250);
            }}
            onKeepRest={() => setRestWarning(null)}
          />
          <ExerciseLibrarySheet open={libraryOpen} onOpenChange={setLibraryOpen} userId={user.id} />
          <RoutineEditor
            open={routineEditor !== null}
            onOpenChange={(open) => { if (!open) setRoutineEditor(null); }}
            routine={editedRoutine}
            sessions={savedRoutine ? savedSessions : editedRoutine ? dayPlans.filter((plan) => routineKey(plan) === routineKey(editedRoutine)) : []}
            takenDays={savedRoutine || !editedRoutine ? [] : dayPlans.filter((plan) => !editedRoutine || routineKey(plan) !== routineKey(editedRoutine)).map((plan) => plan.day)}
            limitReached={false}
            problem={(sessions) => {
              const twin = twinRoutine(ownRoutines, sessions, savedRoutine?.id);
              return twin ? `${twinMessage(twin.name)} Cambia algo para guardarla.` : null;
            }}
            onUploadCover={(file) => uploadRoutineCover(user.id, file)}
            onSave={async (routine) => {
              if (savedRoutine || !editedRoutine) {
                const saved = await saveOwnRoutine(routine);
                if (saved !== null) return saved;
              }
              const replaceKey = editedRoutine ? routineKey(editedRoutine) : null;
              const result = await commitRoutine(
                (plans) => saveRoutineSessions(plans, { ...routine, replaceKey }),
                replaceKey ? "Rutina guardada" : "Rutina creada en Mis rutinas",
              );
              return result.ok;
            }}
          />
          <FreeSessionBuilder
            open={freeOpen}
            onOpenChange={setFreeOpen}
            onStart={(exercises) => {
              setResumeWorkout(false);
              const key = freeSessionKey();
              setFreePlans([
                ...dayPlans,
                { day: key, type: "gimnasio", routine_name: FREE_WORKOUT_NAME, muscle_focus: "", exercises },
              ]);
              setTrainingDay(key);
              setFreeOpen(false);
              setTrainingView("tracker");
              setAutoStartWorkout(true);
              setSection("training");
            }}
          />
        </Suspense>
      )}
    </>
  );

  /** Recorrido y bienvenida a Plus, encima de todo: el recorrido mueve el panel de verdad por sus pestañas. */
  const showInTour = (target: TourSection) => {
    if (target === "friends") { openFriends(); return; }
    if (target === "settings") openSettingsPage(null);
    setSection(target === "scan" ? "progress" : target);
    if (target === "scan" || target === "progress") setProgressTab(target === "scan" ? "photos" : "evolution");
    window.scrollTo({ top: 0 });
  };
  const welcomeOverlay = tourOpen || plusWelcome ? (
    <Suspense fallback={null}>
      {tourOpen ? (
        <AppTour
          fresh={tourOpen === "new"}
          steps={typeof tourOpen === "object" ? tourOpen : undefined}
          nutrition={nutrition}
          plusPrice={plans.plus && !campaign && !isIOSNative() && consumerPlan === "free" ? euro(plans.plusPrice) : null}
          onShow={showInTour}
          onBuy={() => handleCompletePayment("training")}
          onClose={() => { const back = tourOpen === NUTRITION_TOUR ? "nutrition" : "home"; setTourOpen(false); setProgressTab("evolution"); setSection(back); }}
          onStart={todaySession?.type === "gimnasio" ? () => { setTourOpen(false); startSession(todaySession.day); } : undefined}
        />
      ) : (
        <PlusWelcome
          onNutrition={() => { setPlusWelcome(false); setSection("nutrition"); window.scrollTo({ top: 0 }); setTourOpen(NUTRITION_TOUR); }}
          onClose={() => setPlusWelcome(false)}
        />
      )}
    </Suspense>
  ) : null;

  const pageContent = (
    <>
      {welcomeOverlay}
      {sharedSheets}
      {user && !workoutMode && section !== "settings" && <ResumeWorkoutBar userId={user.id} onResume={resumeFromDraft} />}
      {visited.map((s) => (
        <div
          key={s}
          // Al cambiar de pestaña la sección entra con un fundido corto (la animación se
          // reinicia al pasar de «hidden» a visible); sin animación con «reducir movimiento».
          className={s === section
            ? `flex min-w-0 flex-1 flex-col justify-start pt-2 animate-in fade-in-0 slide-in-from-bottom-1 duration-300 ease-out motion-reduce:animate-none${s === "chat" && chatFills ? " min-h-0" : ""}`
            : "hidden"}
        >
          {renderContent(s)}
        </div>
      ))}
    </>
  );

  // Mobile: app shell con barra inferior tipo nativa
  if (isMobile) {
    return (
      <>
      <PageHead
        title="Mi panel · Autopilot"
        description="Tu plan diario de entrenamiento y nutrición."
        path="/dashboard"
        noindex
      />
      <MobileAppShell
        title={settingsTitle ?? MOBILE_TITLES[section]}
        back={settingsTitle ? { label: friendsFrom ? MOBILE_TITLES[friendsFrom] : "Ajustes", onClick: () => { void hapticTap(); leaveSettingsPage(); } } : undefined}
        // Una página de Ajustes lleva su título en la barra, como en la app.
        largeTitle={LARGE_TITLE_TABS.includes(section) && !settingsTitle}
        greeting={greetingHeader}
        titleInContent={section === "home"}
        active={section}
        onChange={setSection}
        profileName={profileName}
        profileAvatar={avatarSrc(profileAvatar)}
        lockedTabs={[]}
        hiddenTabs={hideChat ? ["chat"] : []}
        nutritionTab={nutrition && !plusWelcome}
        onSettings={() => setSection("settings")}
        // Sin su pestaña, Nutrición se abre desde Hoy y se vuelve con la flecha.
        pushedTabs={nutrition ? PUSHED_TABS : PUSHED_WITH_NUTRITION}
        onRefresh={() => fetchData()}
        workoutMode={workoutMode}
        headerAction={helpChat}
        headerLeading={streakHeader}
        onQuickTrain={section !== "home" && section !== "training" && section !== "settings" ? () => {
          setAutoStartWorkout(false);
          setSection("home");
        } : undefined}
      >
        {pageContent}
      </MobileAppShell>
      </>
    );
  }

  return (
    <SidebarProvider defaultOpen={true}>
      <PageHead
        title="Mi panel · Autopilot"
        description="Tu plan diario de entrenamiento y nutrición."
        path="/dashboard"
        noindex
      />
      <div className="min-h-screen flex w-full bg-background">
        <div className={workoutMode ? "hidden" : ""}>
          <UserSidebar
            section={section as UserSection}
            onNavigate={(s) => setSection(s as MobileTab)}
            onSignOut={handleSignOut}
            profileName={profileName}
            profileAvatar={avatarSrc(profileAvatar)}
            lockedSections={[]}
            hiddenSections={hideChat ? ["chat"] : []}
            nutrition={nutrition}
          />
        </div>

        <div className={`flex min-w-0 flex-1 flex-col ${workoutMode ? "h-dvh overflow-hidden" : ""}`}>
          {/* Top bar */}
          <header className={`app-chrome sticky top-0 z-50 flex h-14 lg:h-16 items-center gap-3 border-b-[0.5px] px-4 lg:px-6 ${workoutMode ? "hidden" : ""}`}>
            <SidebarTrigger />
            {settingsTitle && (
              // En PC la lista de Ajustes sigue a la vista: no hace falta volver.
              <button
                type="button"
                onClick={() => { void hapticTap(); leaveSettingsPage(); }}
                aria-label={`Volver a ${friendsFrom ? SECTION_LABELS[friendsFrom] : "Ajustes"}`}
                className="-ml-1 flex min-h-11 items-center gap-0.5 px-1 type-body text-primary transition-opacity active:opacity-60 lg:hidden"
              >
                <ChevronLeft className="h-5 w-5" strokeWidth={2.5} aria-hidden />{friendsFrom ? SECTION_LABELS[friendsFrom] : "Ajustes"}
              </button>
            )}
            {/* El título ya va grande en la pantalla; aquí solo si no lo lleva. */}
            <div className="min-w-0 flex-1">
              {(settingsTitle || (!greetingHeader && section !== "home")) && (
                <h1 className={`truncate type-headline ${settingsTitle ? "lg:hidden" : ""}`}>{settingsTitle ?? SECTION_LABELS[section]}</h1>
              )}
            </div>
            {streakHeader}
            {helpChat}
          </header>

          <main className={`min-w-0 flex-1 overflow-y-auto bg-background ${workoutMode ? "h-dvh p-0" : "p-4 md:p-8 lg:p-10 lg:pt-8"}`}>
            <div className={workoutMode ? "h-full w-full" : "mx-auto w-full max-w-[1180px]"}>
              {!workoutMode && greetingHeader && <div className={`mb-5 ${settingsTitle ? "hidden lg:block" : ""}`}>{greetingHeader}</div>}
              {pageContent}
            </div>
          </main>
        </div>
      </div>
    </SidebarProvider>
  );
};

export default Dashboard;
