import { CANCEL_COPY, sendFeedback } from "@/shared/lib/feedback";
import { CancelPlusSheet, FeedbackForm } from "@/app/components/FeedbackForms";
import { forgetAccount } from "@/shared/lib/accounts";
import { avatarId, avatarMark, avatarSrc, type AvatarId } from "@/shared/lib/avatarChoices";
import { loadMyShowcase, saveMyShowcase, type MyShowcase } from "@/shared/lib/friendShowcase";
import { goalFor, goalLine, ownedAchievements } from "@/shared/lib/rewards";
import { lookFaces, useAppLook } from "@/shared/lib/appLook";
import { blockUser, loadBlocks, SAFETY_COPY, type Blocked } from "@/shared/lib/safety";
import { OPEN_PLUS_WELCOME, OPEN_TOUR } from "@/shared/lib/plusWelcome";
import { FOOD_COPY, FOOD_LIKES, readAllergies, readLikes, writeLikes } from "@/shared/lib/foodPrefs";
import { FoodPicker } from "@/app/components/FoodPicker";
import { MedalTester } from "@/app/components/habit/MedalReveal";
import RestSoundSettings from "@/app/components/settings/RestSoundSettings";
import PlanCard from "@/app/components/settings/PlanCard";
import PlusOffer from "@/app/components/settings/PlusOffer";
import NoticesRow from "@/app/components/NoticesRow";
import AccountSwitcher from "@/app/components/AccountSwitcher";
import LinkedAccounts from "@/app/components/settings/LinkedAccounts";
import { errorMessage } from "@/shared/lib/runtimeValues";
import { useState, useEffect, useLayoutEffect, useRef, type ReactNode } from "react";
import { createPortal } from "react-dom";
import { NAV_ACTION_ID, SETTINGS_PAGE_TITLES } from "@/shared/lib/settingsPages";
import { useWide } from "@/shared/hooks/use-mobile";
import { cn } from "@/shared/lib/utils";
import { useTheme } from "next-themes";
import { Switch } from "@/shared/components/ui/switch";
import { useAuth } from "@/shared/contexts/AuthContext";
import { supabase } from "@/shared/integrations/supabase/client";
import { useNavigate } from "react-router-dom";
import { adminTrains, setAdminTrains } from "@/shared/lib/adminMode";
import { Button } from "@/shared/components/ui/button";
import { Input } from "@/shared/components/ui/input";
import { Textarea } from "@/shared/components/ui/textarea";
import { Spinner } from "@/shared/components/ui/spinner";
import { ListGroup, ListRow } from "@/shared/components/ui/list";
import { Tabs, TabsList, TabsTrigger } from "@/shared/components/ui/tabs";
import { toast } from "sonner";

// Calendar feature - enabled in v1.6, hidden in v1.0
const ENABLE_CALENDAR = false;

import { ImagePlus,
  User, ExternalLink, Calendar, CalendarClock, Check, Unplug, Link2, RefreshCw,
  Download, FileText, MessageSquare, ChevronLeft, ChevronRight, Dumbbell, KeyRound, Lock, LogOut, Medal, Moon, ShieldCheck, Target, Users, Images, SlidersHorizontal, Minus, Smartphone, Sun, Trash2 } from "lucide-react";
import {
  AlertDialog, AlertDialogAction, AlertDialogCancel, AlertDialogContent,
  AlertDialogDescription, AlertDialogFooter, AlertDialogHeader, AlertDialogTitle,
} from "@/shared/components/ui/alert-dialog";
import { MONTHLY_PRICE_EUR, DEFAULT_YEARLY_PRICE_EUR } from "@/shared/config/pricing";
import { FriendsCard, useFriends } from "@/app/components/habit/Friends";
import { openGroupNext, unreadLine, useGroupChats } from "@/shared/lib/groupChat";
import FriendsPage from "@/app/components/habit/FriendsPage";
import { getWorkoutLayout, getWorkoutRestSeconds, REST_PRESETS, setWorkoutLayout, setWorkoutRestSeconds, getWorkoutView, setWorkoutView, type WorkoutLayout, type WorkoutView } from "@/shared/lib/workoutPreferences";
import { getConsumerPlan, type ConsumerPlan } from "@/shared/lib/entitlements";
import { TIERS } from "@/shared/config/tiers";
import { getAvailabilityDayCount, getAvailabilityHours } from "@/shared/lib/availability";
import { euro, usePlanAvailability } from "@/shared/lib/planCatalog";
import { hapticNotify, hapticSelection, hapticTap } from "@/shared/lib/native";
import { isIOSNative, isNativeApp, supportsMultipleAccounts } from "@/shared/lib/platform";
import { compressImage, isHeicImage, toBrowserFriendlyImage } from "@/shared/lib/imageCompression";
import type { Json } from "@/shared/integrations/supabase/types";

import { useFreeCampaign } from "@/shared/lib/freeCampaign";

// Los mismos objetivos que el cuestionario de inicio (antes eran otros y no coincidían).
const GOALS = [
  { value: "lose_weight", label: "Perder grasa" },
  { value: "gain_muscle", label: "Ganar músculo" },
  { value: "recomp", label: "Recomposición" },
  { value: "general_health", label: "Fuerza y salud" },
];

const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
// La foto se comprime antes de subir: aceptamos el original de la cámara (hasta
// 10 MB) y exigimos que el resultado comprimido quede por debajo de 2 MB.
const AVATAR_MAX_SOURCE_BYTES = 10 * 1024 * 1024;
const AVATAR_MAX_UPLOAD_BYTES = 2 * 1024 * 1024;

/** Los errores de Supabase Auth llegan en inglés; aquí se explican en español. */
const emailChangeError = (message: string): string => {
  const text = message.toLowerCase();
  if (text.includes("rate limit") || text.includes("too many")) return "Has pedido demasiados cambios de correo. Espera unos minutos y vuelve a intentarlo.";
  if (text.includes("already") || text.includes("registered") || text.includes("exists")) return "Ese correo ya está en uso en otra cuenta.";
  if (text.includes("invalid") || text.includes("format")) return "Ese correo no parece válido. Revisa que tenga el formato nombre@dominio.com.";
  return "No se pudo cambiar el correo. Inténtalo de nuevo o escríbenos por el chat.";
};

type RowSaveState = "idle" | "saving" | "saved";


const rowInput = "h-11 min-w-0 flex-1 rounded-none border-0 bg-transparent px-0 text-right shadow-none [appearance:textfield] [&::-webkit-inner-spin-button]:appearance-none [&::-webkit-outer-spin-button]:appearance-none focus-visible:ring-0 focus-visible:ring-offset-0";
const blockTextarea = "rounded-none bg-transparent px-4";

// Row with the label on the left and the value right-aligned, like a UITableView text field cell.
const FieldRow = ({ label, htmlFor, children }: { label: string; htmlFor: string; children: ReactNode }) => (
  <div className="group/row flex min-h-[52px] items-center">
    <div className="flex min-h-[52px] min-w-0 flex-1 items-center gap-3 group-[:not(:last-child)]/row:sep-b">
      <label htmlFor={htmlFor} className="shrink-0 type-body">{label}</label>
      {children}
    </div>
  </div>
);

// Single-choice row with a trailing check, as in Settings > General > Language.
// `focusable` gives the group a single tab stop (roving tabindex); arrows move within it.
const OptionRow = ({ label, selected, focusable, onSelect }: { label: string; selected: boolean; focusable: boolean; onSelect: () => void }) => (
  <button
    type="button"
    role="radio"
    aria-checked={selected}
    tabIndex={focusable ? 0 : -1}
    onClick={onSelect}
    className="group/row flex min-h-[52px] w-full items-center text-left transition-opacity duration-150 active:opacity-60 focus-visible:bg-accent focus-visible:outline-none"
  >
    <span className="flex min-h-[44px] min-w-0 flex-1 items-center gap-3 py-[11px] group-[:not(:last-child)]/row:sep-b">
      <span className="min-w-0 flex-1 truncate type-body">{label}</span>
      {selected ? <Check className="h-5 w-5 shrink-0 text-primary" strokeWidth={2.5} aria-hidden="true" /> : null}
    </span>
  </button>
);

/**
 * Guardar va en la barra, como al editar un contacto en el iPhone: apagado hasta que cambias algo.
 * Sin esa barra (web ancha y admin), el botón de siempre al final.
 */
const SaveAction = ({ inBar, state, changed, label, onSave }: { inBar: boolean; state: RowSaveState; changed: boolean; label: string; onSave: () => void }) => {
  const [slot, setSlot] = useState<HTMLElement | null>(null);
  useLayoutEffect(() => { setSlot(inBar ? document.getElementById(NAV_ACTION_ID) : null); }, [inBar]);
  const text = (idle: string) => state === "saving" ? "Guardando…" : state === "saved" && !changed ? (
    <span className="inline-flex items-center gap-1.5"><Check className="h-4 w-4" aria-hidden="true" strokeWidth={2.5} />Guardado</span>
  ) : idle;
  if (slot) return createPortal(
    <button type="button" disabled={!changed || state === "saving"} onClick={() => { void hapticTap(); onSave(); }}
      className="flex h-11 items-center rounded-full px-4 type-headline tabbar-glass transition-opacity active:opacity-60 disabled:text-muted-foreground focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
      {text("Guardar")}
    </button>, slot);
  return <Button size="lg" className="w-full lg:w-auto lg:min-w-[200px] lg:self-end" disabled={state === "saving"} onClick={onSave}>{text(label)}</Button>;
};

const SettingsPanel = ({ onUpgrade, kcal, adminMode = false, page: controlledPage, onPageChange }: {
  /** Las calorías del día, para la oferta de Plus. */
  kcal?: number | null;
  onUpgrade?: (plan: "training" | "full") => void;
  adminMode?: boolean;
  /** Sección abierta controlada desde fuera: el panel pone su título grande y el botón de volver. */
  page?: string | null;
  onPageChange?: (page: string | null) => void;
} = {}) => {
  const plans = usePlanAvailability();
  const { theme, setTheme } = useTheme();
  const campaign = useFreeCampaign();
  const hideForAdmin = adminMode ? " hidden" : "";
  // Índice de Ajustes: cada fila abre su sección sola, con «Ajustes» para volver. Antes bajaba
  // a ella y debajo del índice seguían todas las secciones (parecía la versión vieja). El admin
  // no tiene índice y lo ve todo seguido.
  const [ownPage, setOwnPage] = useState<string | null>(null);
  // En PC, como Ajustes del Mac: la lista siempre a la izquierda y la página al lado (de entrada, tu perfil).
  const wide = useWide() && !adminMode;
  const page = (controlledPage !== undefined ? controlledPage : ownPage) ?? (wide ? "ajustes-perfil" : null);
  const setPage = onPageChange ?? setOwnPage;
  const hubOpen = !adminMode && (wide || page === null);
  const only = (...ids: string[]) => (adminMode || (page !== null && ids.includes(page)) ? "" : " hidden");
  const onHub = adminMode || hubOpen ? "" : " hidden";
  const openPage = (id: string | null) => { setPage(id); window.scrollTo({ top: 0 }); };
  const { user, signOut } = useAuth();
  const navigate = useNavigate();
  const fileInputRef = useRef<HTMLInputElement>(null);

  const [loading, setLoading] = useState(true);
  // Estado de guardado por fila: la de perfil y la de datos tienen el suyo para
  // que "Guardado" no aparezca en la fila equivocada.
  const [profileSaveState, setProfileSaveState] = useState<RowSaveState>("idle");
  const [dataSaveState, setDataSaveState] = useState<RowSaveState>("idle");
  // Correo nuevo a la espera de que Supabase mande la confirmación.
  const [pendingEmail, setPendingEmail] = useState("");
  // El plan de comidas deja de cuadrar cuando cambian peso, objetivo, dieta o alergias.
  const [mealsOutdated, setMealsOutdated] = useState(false);
  const [regeneratingMeals, setRegeneratingMeals] = useState(false);
  const [confirmingMeals, setConfirmingMeals] = useState(false);
  const [deleting, setDeleting] = useState(false);
  const [confirmingCancel, setConfirmingCancel] = useState(false);
  const [cancelling, setCancelling] = useState(false);
  const [exporting, setExporting] = useState(false);
  const [confirmingDelete, setConfirmingDelete] = useState(false);

  // Profile
  const [name, setName] = useState("");
  const [email, setEmail] = useState("");
  const [avatarUrl, setAvatarUrl] = useState("");
  // URL de la foto que no cargó: se muestra la inicial en vez del icono de imagen rota.
  const [failedAvatarUrl, setFailedAvatarUrl] = useState("");
  const [testingMedals, setTestingMedals] = useState(false);
  const [uploading, setUploading] = useState(false);
  const [privacy, setPrivacy] = useState({ name_public: false, avatar_public: false, progress_public: false });
  // Medallas y rutinas: apagadas hasta que las enciendes. `null`, el servidor aún no lo tiene.
  const [showcase, setShowcase] = useState<MyShowcase | null>(null);
  useEffect(() => { let on = true; if (user && page === "ajustes-privacidad") void loadMyShowcase().then((value) => { if (on) setShowcase(value); }); return () => { on = false; }; }, [user, page]);
  const [blocks, setBlocks] = useState<Blocked[]>([]);
  useEffect(() => { let on = true; if (user && page === "ajustes-privacidad") void loadBlocks().then((list) => { if (on) setBlocks(list); }); return () => { on = false; }; }, [user, page]);
  const unblock = async (id: string) => {
    void hapticTap();
    setBlocks((list) => list.filter((item) => item.user_id !== id));
    if (await blockUser(id, false)) return;
    setBlocks(blocks);
    toast.error(SAFETY_COPY.failed);
  };
  const updateShowcase = async (key: keyof MyShowcase, value: boolean) => {
    if (!showcase) return;
    const next = { ...showcase, [key]: value };
    setShowcase(next);
    if (await saveMyShowcase(next)) return;
    setShowcase(showcase);
    toast.error("No se pudo guardar la privacidad");
    void hapticNotify("error");
  };
  const updatePrivacy = async (key: keyof typeof privacy, value: boolean) => {
    if (!user) return;
    setPrivacy((p) => ({ ...p, [key]: value }));
    const changes: import("@/shared/integrations/supabase/types").TablesUpdate<"profiles"> = { [key]: value };
    const { error } = await supabase.from("profiles").update(changes).eq("user_id", user.id);
    if (error) {
      setPrivacy((p) => ({ ...p, [key]: !value }));
      toast.error("No se pudo guardar la privacidad");
      void hapticNotify("error");
    }
  };

  // Subscription
  const [subscriptionStatus, setSubscriptionStatus] = useState("");
  const [consumerPlan, setConsumerPlan] = useState<ConsumerPlan>("free");
  const [subscriptionEnd, setSubscriptionEnd] = useState<string | null>(null);
  const [loadingPortal, setLoadingPortal] = useState(false);
  const [currentPlan, setCurrentPlan] = useState<"monthly" | "yearly" | null>(null);
  const [yearlyPriceEur, setYearlyPriceEur] = useState<number>(DEFAULT_YEARLY_PRICE_EUR);

  // Password
  const [newPassword, setNewPassword] = useState("");
  const [confirmPassword, setConfirmPassword] = useState("");
  const [changingPassword, setChangingPassword] = useState(false);

  // Onboarding
  const [onboarding, setOnboarding] = useState({
    age: "", height: "", weight: "", goal: "lose_weight",
    sports: "", availability: { days: "", hours: "" },
    nutrition_preferences: "", allergies: "",
  });
  const [hasOnboarding, setHasOnboarding] = useState(false);
  // Copia de lo guardado para saber si el cambio afecta a la nutrición (peso,
  // objetivo, dieta o alergias) sin fiarse de re-renderizados.
  const [savedNutrition, setSavedNutrition] = useState({
    weight: "", goal: "lose_weight", nutrition_preferences: "", allergies: "",
  });
  const [originalAvailability, setOriginalAvailability] = useState<Record<string, Json | undefined>>({});
  const [availabilityEdited, setAvailabilityEdited] = useState(false);

  // Google Calendar connection
  const [gcalConnected, setGcalConnected] = useState(false);
  const [gcalLastSync, setGcalLastSync] = useState<string | null>(null);
  const [gcalLoading, setGcalLoading] = useState(false);
  const [restSeconds, setRestSeconds] = useState(60);
  const social = useFriends();
  const chats = useGroupChats();
  const unread = unreadLine(chats ?? []);
  const [workoutView, setWorkoutViewState] = useState<WorkoutView>("list");
  const [workoutLayout, setWorkoutLayoutState] = useState<WorkoutLayout>("rows");

  useEffect(() => {
    if (!user) return;
    const fetch = async () => {
      const [{ data: profile }, { data: onb }] = await Promise.all([
        supabase.from("profiles").select("name, email, avatar_url, subscription_status, subscription_tier, subscription_end, payment_status, stripe_payment_id, name_public, avatar_public, progress_public").eq("user_id", user.id).maybeSingle(),
        supabase.from("onboarding").select("*").eq("user_id", user.id).maybeSingle(),
      ]);

      if (profile) {
        setName(profile.name || "");
        // Auth es la fuente de verdad del correo: profiles.email pudo quedar
        // desfasado por el flujo antiguo que lo escribía antes de confirmarlo.
        setEmail(user.email || profile.email || "");
        // La sesión puede traer un cambio de correo aún sin confirmar.
        if (user.new_email) setPendingEmail(user.new_email);
        setAvatarUrl(profile.avatar_url || "");
        setPrivacy({ name_public: !!profile.name_public, avatar_public: !!profile.avatar_public, progress_public: !!profile.progress_public });
        setSubscriptionStatus(profile.subscription_status || "inactive");
        setConsumerPlan(getConsumerPlan(profile));
        setSubscriptionEnd(profile.subscription_end);
      }

      if (onb) {
        setHasOnboarding(true);
        const avail = onb.availability;
        setOriginalAvailability(avail !== null && typeof avail === "object" && !Array.isArray(avail) ? avail : {});
        setAvailabilityEdited(false);
        const saved = {
          weight: onb.weight?.toString() || "",
          goal: onb.goal || "lose_weight",
          nutrition_preferences: onb.nutrition_preferences || "",
          allergies: onb.allergies || "",
        };
        setSavedNutrition(saved);
        setOnboarding({
          age: onb.age?.toString() || "", height: onb.height?.toString() || "",
          weight: saved.weight, goal: saved.goal,
          sports: onb.sports || "",
          availability: { days: getAvailabilityDayCount(avail)?.toString() ?? "", hours: getAvailabilityHours(avail)?.toString() ?? "" },
          nutrition_preferences: saved.nutrition_preferences, allergies: saved.allergies,
        });
      }
      setRestSeconds(getWorkoutRestSeconds(user.id));
      setWorkoutViewState(getWorkoutView(user.id));
      setWorkoutLayoutState(getWorkoutLayout(user.id));
      setLoading(false);

      // Fetch current plan (monthly/yearly) from check-subscription + yearly price
      supabase.rpc("get_public_settings").then(({ data }) => {
        const row = Array.isArray(data) ? data[0] : data;
        if (row?.yearly_price_eur) setYearlyPriceEur(row.yearly_price_eur);
      });
      supabase.functions.invoke("check-subscription").then(({ data }) => {
        if (data?.plan === "monthly" || data?.plan === "yearly") setCurrentPlan(data.plan);
      });

      // Fetch Google Calendar connection status
      supabase
        .from("google_calendar_connections")
        .select("last_sync_at")
        .eq("user_id", user.id)
        .maybeSingle()
        .then(({ data }) => {
          setGcalConnected(!!data);
          setGcalLastSync(data?.last_sync_at || null);
        });
    };
    fetch();
  }, [user]);

  const handleConnectGoogle = async () => {
    setGcalLoading(true);
    try {
      const { data, error } = await supabase.functions.invoke("gcal-oauth-start", {
        body: { return_to: window.location.href },
      });
      if (error) throw error;
      if (data?.url) window.location.href = data.url;
    } catch {
      toast.error("No se pudo iniciar la conexión con Google");
      void hapticNotify("error");
      setGcalLoading(false);
    }
  };

  const handleSyncGoogle = async () => {
    setGcalLoading(true);
    try {
      const { data, error } = await supabase.functions.invoke("gcal-sync");
      if (error) throw error;
      const parts = [`${data.synced}/${data.total} eventos sincronizados`];
      if (data.deleted) parts.push(`${data.deleted} obsoletos eliminados`);
      toast.success(parts.join(" · "));
      void hapticNotify("success");
      if (data.errors?.length) {
        toast.error(`${data.errors.length} eventos fallaron. Revisa los logs.`);
        void hapticNotify("error");
        console.warn("[gcal-sync] errors:", data.errors);
      }
      setGcalLastSync(new Date().toISOString());
    } catch {
      toast.error("Error al sincronizar");
      void hapticNotify("error");
    } finally {
      setGcalLoading(false);
    }
  };

  const handleDisconnectGoogle = async () => {
    setGcalLoading(true);
    try {
      const { error } = await supabase.functions.invoke("gcal-disconnect");
      if (error) throw error;
      setGcalConnected(false);
      setGcalLastSync(null);
      toast.success("Google Calendar desconectado");
    } catch {
      toast.error("Error al desconectar");
      void hapticNotify("error");
    } finally {
      setGcalLoading(false);
    }
  };

  /** Sube la foto (la tuya o una de Autopilot) y la guarda en tu perfil. */
  const look = useAppLook();
  const saveAvatar = async (image: Blob, choice?: AvatarId) => {
    if (!user) return;
    const ext = /^image\/(png|webp|gif)$/.exec(image.type)?.[1] ?? "jpg";
    const path = `${user.id}/avatar.${ext}`;
    const { error: uploadError } = await supabase.storage
      .from("avatars")
      .upload(path, image, { upsert: true, contentType: image.type });
    if (uploadError) {
      toast.error("No se pudo subir la foto. Inténtalo de nuevo.");
      void hapticNotify("error");
      return;
    }

    const { data: publicUrl } = supabase.storage.from("avatars").getPublicUrl(path);
    await setProfilePhoto(`${publicUrl.publicUrl}?t=${Date.now()}${choice ? avatarMark(choice) : ""}`);
  };
  const setProfilePhoto = async (url: string) => {
    if (!user) return;
    const { error: profileError } = await supabase.from("profiles").update({ avatar_url: url }).eq("user_id", user.id);
    if (profileError) {
      toast.error("La foto se subió pero no se pudo guardar en tu perfil. Inténtalo de nuevo.");
      void hapticNotify("error");
      return;
    }
    setAvatarUrl(url);
    setFailedAvatarUrl("");
    toast.success("Foto actualizada");
    void hapticNotify("success");
  };
  const chooseAvatar = async (choice: AvatarId, src: string) => {
    if (uploading) return;
    void hapticSelection();
    setUploading(true);
    try { await saveAvatar(await (await fetch(src)).blob(), choice); }
    catch { toast.error("No se pudo cambiar la foto. Inténtalo de nuevo."); }
    finally { setUploading(false); }
  };

  const handleAvatarUpload = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    // Permite volver a elegir la misma foto aunque la validación falle.
    e.target.value = "";
    if (!file || !user) return;
    if (!file.type.startsWith("image/")) {
      toast.error("Ese archivo no es una imagen. Usa JPG, PNG o WebP.");
      void hapticNotify("error");
      return;
    }
    if (file.size > AVATAR_MAX_SOURCE_BYTES) {
      toast.error("La imagen es demasiado grande (máximo 10 MB).");
      void hapticNotify("error");
      return;
    }

    setUploading(true);
    try {
      // Comprimimos en el navegador antes de subir: una foto de cámara pesa
      // 4-12 MB y la de perfil se muestra a 80 px, así que no hace falta.
      const browserFriendly = await toBrowserFriendlyImage(file);
      if (isHeicImage(browserFriendly)) {
        toast.error("No se pudo convertir la foto HEIC. Elige una foto JPG, PNG o WebP.");
        void hapticNotify("error");
        return;
      }
      const compressed = await compressImage(browserFriendly, { maxDimension: 1024, quality: 0.82, mimeType: "image/jpeg" });
      if (compressed.size > AVATAR_MAX_UPLOAD_BYTES) {
        toast.error("La imagen sigue siendo demasiado grande después de comprimirla. Prueba con otra foto.");
        void hapticNotify("error");
        return;
      }

      await saveAvatar(compressed);
    } catch {
      toast.error("No se pudo preparar la foto. Prueba con otra imagen.");
      void hapticNotify("error");
    } finally {
      setUploading(false);
    }
  };

  const saveProfile = async () => {
    if (!user) return;
    const nextName = name.trim();
    const nextEmail = email.trim().toLowerCase();
    const currentEmail = (user.email || "").trim().toLowerCase();
    const emailChanged = nextEmail !== currentEmail;
    if (emailChanged && !EMAIL_PATTERN.test(nextEmail)) {
      toast.error("Ese correo no parece válido. Revisa que tenga el formato nombre@dominio.com.");
      void hapticNotify("error");
      return;
    }

    setProfileSaveState("saving");
    // 1) Auth manda. Si el cambio de correo falla, no escribimos nada en
    // profiles: nunca mostrar como confirmado un correo que Supabase rechazó.
    let pendingConfirmation = false;
    if (emailChanged) {
      const { data: authData, error: authError } = await supabase.auth.updateUser({ email: nextEmail });
      if (authError) {
        toast.error(emailChangeError(authError.message));
        void hapticNotify("error");
        setProfileSaveState("idle");
        return;
      }
      // Con doble confirmación, user.email sigue siendo el antiguo y el nuevo
      // queda en new_email hasta que la persona lo confirme.
      pendingConfirmation = (authData.user?.email || "").trim().toLowerCase() !== nextEmail;
    }

    // 2) En profiles solo se escribe el correo cuando Auth ya lo aceptó como
    // confirmado; si queda pendiente, solo se guarda el nombre.
    const changes: import("@/shared/integrations/supabase/types").TablesUpdate<"profiles"> = pendingConfirmation
      ? { name: nextName }
      : { name: nextName, ...(emailChanged ? { email: nextEmail } : {}) };
    const { error } = await supabase.from("profiles").update(changes).eq("user_id", user.id);
    if (error) {
      toast.error(pendingConfirmation
        ? "Te enviamos la confirmación del correo, pero no se pudo guardar el nombre. Inténtalo de nuevo."
        : "No se pudo guardar el perfil. Revisa tu conexión e inténtalo de nuevo.");
      void hapticNotify("error");
      setProfileSaveState("idle");
      return;
    }

    if (emailChanged) {
      setEmail(nextEmail);
      setPendingEmail(pendingConfirmation ? nextEmail : "");
    }
    toast.success("Perfil guardado");
    if (pendingConfirmation) {
      toast.info(`Te hemos enviado un correo de confirmación a ${nextEmail}. El cambio se aplicará cuando lo confirmes.`);
    }
    void hapticNotify("success");
    setProfileSaveState("saved");
  };

  const changePassword = async () => {
    if (newPassword.length < 6) { toast.error("La contraseña debe tener al menos 6 caracteres"); void hapticNotify("error"); return; }
    if (newPassword !== confirmPassword) { toast.error("Las contraseñas no coinciden"); void hapticNotify("error"); return; }
    setChangingPassword(true);
    const { error } = await supabase.auth.updateUser({ password: newPassword });
    if (!error) { toast.success("Contraseña actualizada"); void hapticNotify("success"); setNewPassword(""); setConfirmPassword(""); }
    else { toast.error("Error: " + error.message); void hapticNotify("error"); }
    setChangingPassword(false);
  };

  const saveOnboarding = async () => {
    if (!user) return;
    if (availabilityEdited) {
      const days = getAvailabilityDayCount(onboarding.availability);
      if (days === null || days < 1 || getAvailabilityHours(onboarding.availability) === null) {
        toast.error("Indica entre 1 y 7 días y una duración válida para cada sesión.");
        void hapticNotify("error");
        return;
      }
    }

    // Si cambia algo que entra en la fórmula (peso, objetivo, dieta o alergias)
    // las comidas guardadas dejan de cuadrar con los macros nuevos.
    const nextNutrition = {
      weight: onboarding.weight.trim(),
      goal: onboarding.goal,
      nutrition_preferences: onboarding.nutrition_preferences.trim(),
      allergies: onboarding.allergies.trim(),
    };
    const nutritionInputsChanged =
      nextNutrition.weight !== savedNutrition.weight.trim() ||
      nextNutrition.goal !== savedNutrition.goal ||
      nextNutrition.nutrition_preferences !== savedNutrition.nutrition_preferences.trim() ||
      nextNutrition.allergies !== savedNutrition.allergies.trim();

    setDataSaveState("saving");
    const { error } = await supabase.from("onboarding").upsert({
      user_id: user.id,
      age: parseInt(onboarding.age) || null, height: parseFloat(onboarding.height) || null,
      weight: parseFloat(onboarding.weight) || null, goal: onboarding.goal,
      availability: availabilityEdited
        ? { ...originalAvailability, ...onboarding.availability, auto_calculated: false }
        : originalAvailability,
      // Lo que no se ve aquí no se envía (deportes nunca, comida solo con Plus): así un fallo
      // al cargar nunca borra lo guardado sin que se vea.
      ...(hasPaidAccess ? { nutrition_preferences: onboarding.nutrition_preferences, allergies: readAllergies(onboarding.allergies, onboarding.nutrition_preferences).join(", ") } : {}),
    }, { onConflict: "user_id" });
    if (error) {
      console.error("saveOnboarding", error);
      toast.error(`No se pudo guardar: ${error.message}`);
      void hapticNotify("error");
      setDataSaveState("idle");
      return;
    }

    setSavedNutrition(nextNutrition);
    void hapticNotify("success");
    toast.success("Datos guardados");
    window.dispatchEvent(new Event("autopilot:onboarding-updated"));

    // La sincronización de macros puede fallar o no aplicar: siempre se informa.
    const { data: sync, error: syncError } = await supabase.functions.invoke("sync-nutrition-macros");
    if (syncError) {
      toast.error("Tus datos se han guardado, pero no se pudo actualizar la nutrición. Inténtalo de nuevo.");
    } else if (sync?.updated) {
      toast.success("Macros actualizados");
      window.dispatchEvent(new Event("autopilot:nutrition-plan-updated"));
      // Las comidas se rehacen solas con los datos nuevos; si falla, el aviso se queda para reintentar.
      if (nutritionInputsChanged) {
        setMealsOutdated(true);
        void regenerateMeals();
      }
    } else {
      switch (sync?.reason) {
        case "no_access":
          toast.info("Tus datos se han guardado. La nutrición no se actualiza porque tu plan actual no la incluye.");
          break;
        case "no_weight":
          toast.info("Tus datos se han guardado. Añade tu peso para que podamos calcular los macros.");
          break;
        case "invalid":
          toast.error("Tus datos se han guardado, pero los macros calculados no son válidos. Revisa peso y objetivo.");
          break;
        default:
          toast.error("Tus datos se han guardado, pero no se pudo actualizar la nutrición.");
      }
    }
    setDataSaveState("saved");
  };

  // "Regenerar comidas": lo hace el servidor (sync-nutrition-macros con
  // regenerate_meals). El cliente no puede escribir nutrition_plan por RLS y
  // generate-plan también regeneraría el entrenamiento (y está bloqueado para
  // Coach), así que esta es la vía que solo cambia las comidas.
  const regenerateMeals = async () => {
    if (!user || regeneratingMeals) return;
    setRegeneratingMeals(true);
    try {
      const { data, error } = await supabase.functions.invoke("sync-nutrition-macros", {
        body: { regenerate_meals: true },
      });
      if (error) {
        toast.error("No se pudieron regenerar las comidas. Revisa tu conexión e inténtalo de nuevo.");
        void hapticNotify("error");
        return;
      }
      if (data?.updated && data?.meals_updated) {
        setMealsOutdated(false);
        window.dispatchEvent(new Event("autopilot:nutrition-plan-updated"));
        toast.success("Comidas actualizadas");
        void hapticNotify("success");
        return;
      }
      if (data?.updated === false) {
        if (data.reason === "no_access") toast.info("Tu plan actual no incluye nutrición, así que no se pueden regenerar las comidas.");
        else if (data.reason === "no_weight") toast.error("Añade tu peso antes de regenerar las comidas.");
        else toast.error("No se pudieron regenerar las comidas. Revisa tu peso y objetivo e inténtalo de nuevo.");
        void hapticNotify("error");
        return;
      }
      // Macros sí, comidas no: el aviso de "desactualizado" se queda para reintentar.
      toast.error("Los macros se actualizaron, pero no se pudieron generar las comidas. Inténtalo de nuevo en unos minutos.");
      void hapticNotify("error");
    } catch {
      toast.error("No se pudieron regenerar las comidas. Revisa tu conexión e inténtalo de nuevo.");
      void hapticNotify("error");
    } finally {
      setRegeneratingMeals(false);
    }
  };

  const handleManageSubscription = async () => {
    setLoadingPortal(true);
    const { data, error } = await supabase.functions.invoke("customer-portal");
    const supportMail = "mailto:soporte@autopilotplan.com?subject=Gesti%C3%B3n%20de%20suscripci%C3%B3n%20Autopilot";
    const supportAction = { label: "Escribir", onClick: () => { window.location.href = supportMail; } };
    if (data?.no_customer) {
      toast.info("Tu acceso se gestiona manualmente. Escríbenos a soporte@autopilotplan.com para cambiar o cancelar tu plan.", { action: supportAction });
      setLoadingPortal(false);
      return;
    }
    if (error || !data?.url) {
      toast.error("No se pudo abrir la gestión de tu suscripción. Escríbenos a soporte@autopilotplan.com y lo resolvemos.", { action: supportAction });
      void hapticNotify("error");
      setLoadingPortal(false);
      return;
    }
    if (isNativeApp()) {
      // Nunca `window.open` dentro de la WebView: abre una pestaña que no
      // vuelve a la app. `Browser.open` usa SFSafariViewController.
      const { Browser } = await import("@capacitor/browser");
      await Browser.open({ url: data.url, presentationStyle: "popover" });
    } else {
      window.open(data.url, "_blank");
    }
    setLoadingPortal(false);
  };

  const cancelSubscription = async (reason: string | null, message: string) => {
    setCancelling(true);
    const { data, error } = await supabase.functions.invoke("cancel-subscription");
    setCancelling(false);
    setConfirmingCancel(false);
    if (error || data?.error) {
      toast.error("No se pudo cancelar la suscripción. Inténtalo de nuevo.");
      void hapticNotify("error");
      return;
    }
    if (data?.canceled) {
      void sendFeedback("cancel", message, reason);
      toast.success(CANCEL_COPY.bye);
      void hapticNotify("success");
    } else {
      toast.info("No tienes ningún pago activo que cancelar.");
    }
  };

  const deleteAccount = async () => {
    if (!user) return;
    setDeleting(true);
    const { error } = await supabase.functions.invoke("delete-account");
    if (error) {
      toast.error("Error al eliminar la cuenta. Inténtalo de nuevo.");
      void hapticNotify("error");
      setDeleting(false);
      return;
    }
    // Que no quede en «¿Quién entrena?» ni salude en el acceso.
    forgetAccount(user.id);
    try { localStorage.removeItem("autopilot:last-login"); } catch { /* sin almacenamiento */ }
    await signOut();
    navigate("/");
    toast.success("Cuenta eliminada permanentemente");
  };

  const exportMyData = async () => {
    setExporting(true);
    try {
      const { data: sessionRes } = await supabase.auth.getSession();
      const token = sessionRes?.session?.access_token;
      if (!token) throw new Error("No autenticado");
      const url = `https://enebrcdrdnfkyduzyrzm.supabase.co/functions/v1/export-user-data`;
      const res = await fetch(url, {
        method: "POST",
        headers: { Authorization: `Bearer ${token}` },
      });
      if (!res.ok) throw new Error("Error al exportar");
      const blob = await res.blob();
      const link = document.createElement("a");
      link.href = URL.createObjectURL(blob);
      link.download = `autopilot-mis-datos-${new Date().toISOString().slice(0, 10)}.json`;
      document.body.appendChild(link);
      link.click();
      link.remove();
      toast.success("Tus datos se han descargado");
    } catch (e: unknown) {
      toast.error(errorMessage(e) || "No se pudieron exportar tus datos");
      void hapticNotify("error");
    } finally {
      setExporting(false);
    }
  };

  // Lo guardado, para saber si hay algo que guardar (`savedName` y `savedData` en la app).
  const profileKey = JSON.stringify([name, email]);
  const dataKey = JSON.stringify(onboarding);
  const [savedProfileKey, setSavedProfileKey] = useState(profileKey);
  const [savedDataKey, setSavedDataKey] = useState(dataKey);
  useEffect(() => { if (!loading) { setSavedProfileKey(profileKey); setSavedDataKey(dataKey); } }, [loading]); // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => { if (profileSaveState === "saved") setSavedProfileKey(profileKey); }, [profileSaveState]); // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => { if (dataSaveState === "saved") setSavedDataKey(dataKey); }, [dataSaveState]); // eslint-disable-line react-hooks/exhaustive-deps

  if (loading) {
    return <div className="flex items-center justify-center py-20"><Spinner size="lg" /></div>;
  }

  const iosNoPurchases = isIOSNative();
  const initial = (name || email).trim().charAt(0).toLocaleUpperCase("es");
  const hasPaidAccess = consumerPlan !== "free";
  const isActive = hasPaidAccess && ["active", "trialing"].includes(subscriptionStatus);
  const offersPlus = !campaign && plans.plus && !iosNoPurchases && !hasPaidAccess && Boolean(onUpgrade);
  const planName = consumerPlan === "coach" ? TIERS.full.name : consumerPlan === "plus" ? TIERS.training.name : TIERS.free.name;
  const longDate = (value: string) =>
    new Date(value).toLocaleDateString("es-ES", { day: "numeric", month: "long", year: "numeric" });
  const planCycle = currentPlan === "monthly" ? "Mensual" : "Anual";
  const planCyclePrice = currentPlan === "monthly" ? `${MONTHLY_PRICE_EUR}€/mes` : `${yearlyPriceEur}€/año`;
  // iOS: sin precios, ofertas ni compra in-app (App Store §3.1.1).
  const subscriptionFooter = iosNoPurchases
    ? undefined
    : hasPaidAccess
      ? currentPlan === "monthly"
        ? `Cambia a Anual y ahorra ${MONTHLY_PRICE_EUR * 12 - yearlyPriceEur}€/año desde el portal de gestión.`
        : currentPlan
          ? "Puedes cambiar a Mensual desde el portal de gestión cuando quieras."
          : undefined
      : undefined;

  const setAvailability = (field: "days" | "hours", value: string) => {
    setAvailabilityEdited(true);
    setDataSaveState("idle");
    setOnboarding((o) => ({ ...o, availability: { ...o.availability, [field]: value } }));
  };

  const editOnboarding = (patch: Partial<typeof onboarding>) => {
    setDataSaveState("idle");
    setOnboarding((o) => ({ ...o, ...patch }));
  };

  const selectGoal = (value: string) => {
    void hapticSelection();
    setDataSaveState("idle");
    setOnboarding((o) => ({ ...o, goal: value }));
  };

  // Arrow keys move the selection inside the goal radio group, as the Radix RadioGroup did.
  const handleGoalKeyDown = (e: React.KeyboardEvent<HTMLDivElement>) => {
    const step = e.key === "ArrowDown" || e.key === "ArrowRight" ? 1 : e.key === "ArrowUp" || e.key === "ArrowLeft" ? -1 : 0;
    if (!step) return;
    const radios = Array.from(e.currentTarget.querySelectorAll<HTMLElement>('[role="radio"]'));
    const current = (e.target as HTMLElement).closest<HTMLElement>('[role="radio"]');
    const from = current ? radios.indexOf(current) : -1;
    if (from === -1) return;
    e.preventDefault();
    const to = (from + step + GOALS.length) % GOALS.length;
    selectGoal(GOALS[to].value);
    radios[to]?.focus();
  };
  const leave = async () => { sessionStorage.removeItem("autopilot_section"); await signOut(); navigate("/login", { replace: true }); };
  const goalTabStop = GOALS.some((g) => g.value === onboarding.goal) ? onboarding.goal : GOALS[0].value;

  return (
    <div className={cn("flex w-full flex-col gap-6", wide && "lg:grid lg:grid-cols-[340px_minmax(0,1fr)] lg:items-start lg:gap-10")}>
      {/* Sección abierta: «Ajustes» para volver al índice. */}
      {!adminMode && !wide && page !== null && !onPageChange && (
        <button
          type="button"
          onClick={() => { void hapticTap(); openPage(null); }}
          className="order-first -mb-2 -ml-2 -mt-2 flex min-h-11 w-fit items-center gap-0.5 px-2 type-body text-primary transition-opacity active:opacity-60"
        >
          <ChevronLeft className="h-5 w-5" strokeWidth={2.5} aria-hidden />Ajustes
        </button>
      )}

      <div className={wide ? "flex flex-col gap-6" : "contents"}>
      {/* Ajustes minimalistas, como Ajustes de iOS: el perfil y el índice agrupado, solo títulos; cada fila abre su sección. */}
      {hubOpen && (
        <div className="order-2 flex flex-col gap-6">
          {/* Tu cuenta, como la primera fila de Ajustes de iOS: foto, nombre y correo; abre «Perfil». */}
          <button
            type="button"
            aria-label="Perfil"
            onClick={() => { void hapticTap(); openPage("ajustes-perfil"); }}
            className="surface-card flex w-full items-center gap-3.5 p-4 text-left transition-opacity duration-150 active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
          >
            <span aria-hidden="true" className="flex h-[54px] w-[54px] shrink-0 items-center justify-center overflow-hidden rounded-full bg-secondary type-title2 text-primary">
              {avatarUrl && avatarUrl !== failedAvatarUrl
                ? <img decoding="async" src={avatarSrc(avatarUrl)} alt="" onError={() => setFailedAvatarUrl(avatarUrl)} className="h-full w-full object-cover" />
                : initial || <User className="h-7 w-7 text-muted-foreground" />}
            </span>
            <span className="min-w-0 flex-1">
              <span className="block truncate type-title3">{name || "Tu perfil"}</span>
              <span className="block truncate type-subhead text-muted-foreground">{email}</span>
            </span>
            <ChevronRight className="h-4 w-4 shrink-0 text-muted-foreground/60" strokeWidth={2.5} aria-hidden="true" />
          </button>
          {/* Solo mientras te espera algo que leer: abre el chat directamente (`unreadRow` en la app). */}
          {!adminMode && unread.count > 0 && (
            <button type="button" onClick={() => { void hapticTap(); const first = chats?.find((c) => c.unread > 0); if (first) openGroupNext(first.group_id); openPage("ajustes-amigos"); }}
              className="surface-card flex w-full items-center gap-3.5 p-4 text-left transition-opacity duration-150 active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
              <span className="min-w-0 flex-1"><span className="block truncate type-headline">{unread.title}</span><span className="mt-0.5 block type-subhead text-muted-foreground">{unread.text}</span></span>
              <span aria-hidden="true" className="h-2.5 w-2.5 shrink-0 rounded-full bg-[hsl(var(--brand))]" />
              <ChevronRight className="h-4 w-4 shrink-0 text-muted-foreground/60" strokeWidth={2.5} aria-hidden="true" />
            </button>
          )}
          {/* Lo único de la suscripción en el índice (`plusBanner` en la app): sin plan de pago, Plus; con él, tu plan. */}
          {(offersPlus || consumerPlan !== "free") && (
            <button type="button" onClick={() => { void hapticTap(); openPage("ajustes-plan"); }}
              className="surface-card flex w-full items-center gap-3.5 p-4 text-left transition-opacity duration-150 active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
              <span className="min-w-0 flex-1">
                <span className="block type-headline">{offersPlus ? `Pásate a ${plans.plusName}` : `Autopilot ${planName}`}</span>
                <span className="mt-0.5 block type-subhead text-muted-foreground">{offersPlus ? "Comidas y escáner completo, 7 días gratis" : "Gestiona tu suscripción"}</span>
              </span>
              <ChevronRight className="h-4 w-4 shrink-0 text-muted-foreground/60" strokeWidth={2.5} aria-hidden="true" />
            </button>
          )}
          {[
            { title: "Tu entreno", rows: [
              { id: "ajustes-datos", icon: Target, title: "Tus datos y objetivo", show: hasOnboarding },
              { id: "ajustes-entreno", icon: Dumbbell, title: "Tu forma de entrenar", show: true },
            ] },
            { title: "La app", rows: [
              { id: "ajustes-apariencia", icon: Moon, title: "Apariencia", show: true },
              { id: "ajustes-sugerencias", icon: MessageSquare, title: "Sugerencias", show: !(user && adminTrains(user.id)) },
            ] },
            { title: "Cuenta y privacidad", rows: [
              { id: "ajustes-contrasena", icon: KeyRound, title: "Contraseña", show: true },
              { id: "ajustes-cuentas", icon: Users, title: "Cuentas en este dispositivo", show: supportsMultipleAccounts() },
              { id: "ajustes-privacidad", icon: ShieldCheck, title: "Privacidad y mis datos", show: true },
              { id: "ajustes-legal", icon: FileText, title: "Legal", show: true },
            ] },
          ].map((group) => (
            <ListGroup key={group.title} header={group.title} className="[&>div]:isolate">
              {group.rows.filter((row) => row.show).map(({ id, icon: Icon, title }) => (
                <ListRow
                  key={id}
                  // Icono suelto y fino, sin cajita, como en el iPhone.
                  leading={(
                    <span aria-hidden className="flex h-8 w-7 items-center justify-center">
                      <Icon className="h-5 w-5 text-foreground" strokeWidth={1.75} />
                    </span>
                  )}
                  title={title}
                  className={wide && page === id ? "font-semibold before:absolute before:inset-x-[-10px] before:inset-y-1 before:-z-[1] before:rounded-[12px] before:bg-foreground/10" : undefined}
                  chevron
                  onClick={() => {
                    void hapticTap();
                    openPage(id);
                  }}
                />
              ))}
            </ListGroup>
          ))}
        </div>
      )}

      {/* Encima de «Cerrar sesión», y solo en una cuenta admin que está entrenando (`adminSection` en la app). */}
      {!adminMode && user && adminTrains(user.id) && (
        <ListGroup className={`order-8${onHub}`} header="Administración">
          <ListRow
            leading={<span aria-hidden className="flex h-8 w-7 items-center justify-center"><SlidersHorizontal className="h-5 w-5 text-foreground" strokeWidth={1.75} /></span>}
            title="Administrar la app"
            chevron
            onClick={() => { void hapticTap(); setAdminTrains(user.id, false); navigate("/admin"); }}
          />
          <ListRow
            leading={<span aria-hidden className="flex h-8 w-7 items-center justify-center"><Medal className="h-5 w-5 text-foreground" strokeWidth={1.75} /></span>}
            title="Probar las medallas"
            chevron
            onClick={() => { void hapticTap(); setTestingMedals(true); }}
          />
          <ListRow
            leading={<span aria-hidden className="flex h-8 w-7 items-center justify-center"><Images className="h-5 w-5 text-foreground" strokeWidth={1.75} /></span>}
            title="Ver cómo funciona la app"
            chevron
            onClick={() => { void hapticTap(); window.dispatchEvent(new Event(OPEN_TOUR)); }}
          />
        </ListGroup>
      )}

      <MedalTester open={testingMedals} onOpenChange={setTestingMedals} />

      {/* Sign out */}
      <ListGroup className={`order-9${onHub}`} aria-label="Sesión">
        <ListRow
          title="Cerrar sesión"
          destructive
          onClick={() => void leave()}
        />
        {/* En la misma tarjeta que «Cerrar sesión»; abre su pantalla, como en el iPhone. */}
        {!hideForAdmin && <ListRow title="Eliminar cuenta" chevron onClick={() => { void hapticTap(); openPage("ajustes-eliminar"); }} />}
      </ListGroup>
      </div>

      <div className={wide ? "flex min-w-0 flex-col gap-6" : "contents"}>
      {wide && page === "ajustes-amigos" && (
        <button type="button" onClick={() => { void hapticTap(); openPage("ajustes-perfil"); }} className="-mb-4 inline-flex min-h-11 items-center gap-1 self-start type-body transition-opacity active:opacity-60">
          <ChevronLeft className="h-5 w-5" aria-hidden="true" />Perfil
        </button>
      )}
      {wide && page && <h2 className="type-title1">{SETTINGS_PAGE_TITLES[page]}</h2>}
      {/* Profile */}
      {!adminMode && social.username && (
        <div id="ajustes-amigos" className={`order-1 scroll-mt-20${only("ajustes-amigos")}`}>{user && page === "ajustes-amigos" && <FriendsPage userId={user.id} social={social} />}</div>
      )}
      <div id="ajustes-perfil" className={`order-1 flex scroll-mt-20 flex-col gap-6${only("ajustes-perfil")}`}>
        {/* Foto grande y centrada: encabeza «Perfil» (y el admin). */}
        <div className="flex flex-col items-center px-4 pt-2 text-center">
          <button
            type="button"
            aria-label="Cambiar foto de perfil"
            onClick={() => { void hapticTap(); fileInputRef.current?.click(); }}
            className="relative flex h-[84px] w-[84px] shrink-0 items-center justify-center overflow-hidden rounded-full bg-secondary transition-opacity active:opacity-70"
          >
            {avatarUrl && avatarUrl !== failedAvatarUrl ? (
              <img
                loading="lazy"
                decoding="async"
                src={avatarSrc(avatarUrl)}
                alt=""
                onError={() => setFailedAvatarUrl(avatarUrl)}
                className="h-full w-full object-cover"
              />
            ) : initial ? (
              <span aria-hidden="true" className="type-title1 font-bold text-primary">{initial}</span>
            ) : (
              <User className="h-9 w-9 text-muted-foreground" />
            )}
            {uploading ? (
              <span className="absolute inset-0 flex items-center justify-center bg-background/60">
                <Spinner size="md" className="text-foreground" label="Subiendo foto" />
              </span>
            ) : null}
          </button>
          <input ref={fileInputRef} type="file" accept="image/*" className="hidden" onChange={handleAvatarUpload} />
          <Button variant="plain" size="sm" className="mt-1" disabled={uploading} onClick={() => { void hapticTap(); fileInputRef.current?.click(); }}>
            {uploading ? "Subiendo foto…" : "Cambiar foto"}
          </Button>
          {/* Sin foto propia, o por gusto: el icono de Autopilot, la pantera, la tortuga o las dos. */}
          <div role="group" aria-label="Fotos de Autopilot" className="mt-4 flex flex-wrap justify-center gap-1.5">
            <button type="button" aria-label="Añadir tu propia foto" disabled={uploading} onClick={() => { void hapticTap(); fileInputRef.current?.click(); }}
              className="rounded-full border-[2.5px] border-transparent p-1 transition-transform active:scale-90 disabled:opacity-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
              <span className="flex h-14 w-14 items-center justify-center rounded-full bg-secondary"><ImagePlus className="h-6 w-6" /></span>
            </button>
            {lookFaces(look).map(({ id, title, src }) => {
              const on = avatarId(avatarUrl) === id, goal = on || !user || ownedAchievements(user.id).has(goalFor("face", id)?.id ?? "") ? undefined : goalFor("face", id);
              return (
                <button key={id} type="button" aria-label={goal ? `${title}, bloqueada. ${goalLine(goal)}` : `Usar como foto: ${title}`} aria-pressed={on} disabled={uploading} onClick={() => { if (goal) { void hapticSelection(); toast(goalLine(goal)); } else void chooseAvatar(id, src); }}
                  className={`rounded-full border-[2.5px] p-1 transition-transform active:scale-90 disabled:opacity-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring ${on ? "scale-105 border-foreground" : "border-transparent"}`}>
                  <span className="relative block"><img src={src} alt="" className={`h-14 w-14 rounded-full object-cover ${goal ? "opacity-35" : ""}`} />{goal && <Lock className="absolute inset-0 m-auto h-[18px] w-[18px]" strokeWidth={2.25} aria-hidden="true" />}</span>
                </button>
              );
            })}
            {/* Las que pone el admin en Iconos y fotos. */}
            {look.faces.map((src, i) => {
              const on = avatarUrl === src;
              return (
                <button key={src} type="button" aria-label={`Usar como foto: la ${i + 1} de Autopilot`} aria-pressed={on} disabled={uploading}
                  onClick={() => { void hapticSelection(); setUploading(true); void setProfilePhoto(src).finally(() => setUploading(false)); }}
                  className={`rounded-full border-[2.5px] p-1 transition-transform active:scale-90 disabled:opacity-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring ${on ? "scale-105 border-foreground" : "border-transparent"}`}>
                  <img src={src} alt="" loading="lazy" className="h-14 w-14 rounded-full object-cover" />
                </button>
              );
            })}
          </div>
        </div>

        <ListGroup
          className={only("ajustes-perfil").trim()}
          header={page ? undefined : "Perfil"}
          footer={pendingEmail
            ? `Correo pendiente de confirmar: ${pendingEmail}. Revisa tu bandeja de entrada para aplicarlo.`
            : undefined}
        >
          <FieldRow label="Nombre" htmlFor="settings-name">
            <Input
              id="settings-name"
              value={name}
              onChange={(e) => { setName(e.target.value); setProfileSaveState("idle"); }}
              placeholder="Tu nombre"
              autoCapitalize="words"
              autoComplete="name"
              enterKeyHint="next"
              className={rowInput}
            />
          </FieldRow>
          <FieldRow label="Correo" htmlFor="settings-email">
            <Input
              id="settings-email"
              type="email"
              inputMode="email"
              autoCapitalize="none"
              autoCorrect="off"
              spellCheck={false}
              autoComplete="email"
              enterKeyHint="done"
              aria-label="Correo electrónico"
              value={email}
              onChange={(e) => { setEmail(e.target.value); setProfileSaveState("idle"); }}
              placeholder="email@ejemplo.com"
              className={rowInput}
            />
          </FieldRow>
        </ListGroup>
        <SaveAction inBar={page === "ajustes-perfil"} state={profileSaveState} changed={profileKey !== savedProfileKey} label="Guardar perfil" onSave={() => void saveProfile()} />

        {/* Tus amigos y tu nombre de usuario, en tu perfil. */}
        {!adminMode && <FriendsCard social={social} onOpen={() => { void hapticTap(); openPage("ajustes-amigos"); }} />}
      </div>

      {/* Lo que la gente quiere contarnos. */}
      <div id="ajustes-sugerencias" className={`order-6 scroll-mt-20${hideForAdmin}${only("ajustes-sugerencias")}`}><FeedbackForm /></div>

      {/* Onboarding data */}
      {hasOnboarding && (
        <div id="ajustes-datos" className={`order-2 flex scroll-mt-20 flex-col gap-6${hideForAdmin}${only("ajustes-datos")}`}>
          {mealsOutdated && (
            <div className="rounded-card bg-card px-4 py-3" role="status">
              <p className="type-body font-semibold">{regeneratingMeals ? "Preparando tus comidas…" : "Tu plan de comidas está desactualizado"}</p>
              <p className="mt-1 type-footnote text-muted-foreground">
                {regeneratingMeals ? "Con tus macros y lo que te gusta." : "Has cambiado datos que afectan a tus comidas. Regenéralas para que cuadren."}
              </p>
              <Button
                variant="hero"
                className="mt-3 w-full"
                disabled={regeneratingMeals}
                onClick={() => { void hapticTap(); setConfirmingMeals(true); }}
              >
                {regeneratingMeals ? "Regenerando comidas…" : "Regenerar comidas"}
              </Button>
            </div>
          )}

          <ListGroup header="Tus datos">
            <FieldRow label="Edad" htmlFor="settings-age">
              <Input id="settings-age" type="number" inputMode="numeric" enterKeyHint="next" value={onboarding.age} onChange={(e) => editOnboarding({ age: e.target.value })} className={rowInput} />
            </FieldRow>
            <FieldRow label="Altura (cm)" htmlFor="settings-height">
              <Input id="settings-height" type="number" inputMode="decimal" enterKeyHint="next" value={onboarding.height} onChange={(e) => editOnboarding({ height: e.target.value })} className={rowInput} />
            </FieldRow>
            <FieldRow label="Peso (kg)" htmlFor="settings-weight">
              <Input id="settings-weight" type="number" inputMode="decimal" enterKeyHint="done" value={onboarding.weight} onChange={(e) => editOnboarding({ weight: e.target.value })} className={rowInput} />
            </FieldRow>
          </ListGroup>
          {/* Un solo «Guardar datos», al final (como el iPhone): antes había dos botones que hacían lo mismo. */}

          <ListGroup header="Objetivo">
            <div role="radiogroup" aria-label="Objetivo" onKeyDown={handleGoalKeyDown}>
              {GOALS.map((opt) => (
                <OptionRow
                  key={opt.value}
                  label={opt.label}
                  selected={onboarding.goal === opt.value}
                  focusable={goalTabStop === opt.value}
                  onSelect={() => selectGoal(opt.value)}
                />
              ))}
            </div>
          </ListGroup>

          <ListGroup header="Disponibilidad">
            <FieldRow label="Días/semana" htmlFor="availability-days">
              <Input id="availability-days" type="number" inputMode="numeric" enterKeyHint="next" min={1} max={7} value={onboarding.availability.days} onChange={(e) => setAvailability("days", e.target.value)} className={rowInput} />
            </FieldRow>
            {/* Se guarda en horas; en pantalla, minutos (nadie piensa en «0,92 h»). */}
            <FieldRow label="Minutos/sesión" htmlFor="availability-hours">
              <Input id="availability-hours" type="number" inputMode="numeric" enterKeyHint="done" min={15} max={240} step="5" value={onboarding.availability.hours === "" || onboarding.availability.hours == null ? "" : Math.round(Number(onboarding.availability.hours) * 60)} onChange={(e) => setAvailability("hours", e.target.value === "" ? "" : String(Number(e.target.value) / 60))} className={rowInput} />
            </FieldRow>
          </ListGroup>

          {/* Deportes (calendario) es avanzado: fuera de Ajustes. Lo de comida, solo con Plus. */}
          {hasPaidAccess && <>
            <FoodPicker header="Lo que te gusta" note={FOOD_COPY.likesNote} options={FOOD_LIKES} placeholder={FOOD_COPY.likesPlaceholder}
              value={readLikes(onboarding.nutrition_preferences)}
              onChange={(likes) => editOnboarding({ nutrition_preferences: writeLikes(onboarding.nutrition_preferences, likes) })} />
            <FoodPicker header="Alergias" placeholder={FOOD_COPY.allergiesPlaceholder}
              value={readAllergies(onboarding.allergies, onboarding.nutrition_preferences)}
              onChange={(list) => editOnboarding({ allergies: list.join(", ") })} />
          </>}

          <SaveAction inBar={page === "ajustes-datos"} state={dataSaveState} changed={dataKey !== savedDataKey} label="Guardar datos" onSave={() => void saveOnboarding()} />

          <AlertDialog open={confirmingMeals} onOpenChange={setConfirmingMeals}>
            <AlertDialogContent>
              <AlertDialogHeader>
                <AlertDialogTitle>¿Regenerar tus comidas?</AlertDialogTitle>
                <AlertDialogDescription>
                  Recalcularemos el plan de comidas con tus datos actuales y sustituirá a las comidas guardadas cuando termine. El plan de entrenamiento no cambia.
                </AlertDialogDescription>
              </AlertDialogHeader>
              <AlertDialogFooter stacked>
                <AlertDialogCancel>Ahora no</AlertDialogCancel>
                <AlertDialogAction onClick={() => void regenerateMeals()}>
                  Regenerar comidas
                </AlertDialogAction>
              </AlertDialogFooter>
            </AlertDialogContent>
          </AlertDialog>
        </div>
      )}

      {/* Tres fichas con su dibujo, como en la app (`appearanceSection`). */}
      <section id="ajustes-apariencia" aria-label="Apariencia" className={`order-3 scroll-mt-20${hideForAdmin}${only("ajustes-apariencia")}`}>
        <h3 id="modo-apariencia" className="mb-2.5 px-4 type-subhead font-semibold text-muted-foreground">Modo de apariencia</h3>
        <div role="group" aria-labelledby="modo-apariencia" className="grid grid-cols-3 gap-2.5">
          {([["light", "Claro", Sun], ["dark", "Oscuro", Moon], ["system", "Sistema", Smartphone]] as const).map(([value, label, Icon]) => {
            const on = (theme === "light" || theme === "dark" ? theme : "system") === value;
            return (
              <button key={value} type="button" aria-pressed={on} onClick={() => { void hapticSelection(); setTheme(value); }}
                className={`surface-card flex min-h-[84px] flex-col items-center justify-center gap-2 border-[2.5px] transition-opacity active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring ${on ? "border-foreground" : "border-transparent"}`}>
                <Icon className="h-6 w-6" strokeWidth={1.75} aria-hidden="true" />
                <span className={`type-subhead ${on ? "font-semibold" : ""}`}>{label}</span>
              </button>
            );
          })}
        </div>
        <p className="mt-2.5 type-footnote text-muted-foreground">Sistema cambia con tu dispositivo.</p>
      </section>

      {/* Workout preferences */}
      <ListGroup
        id="ajustes-entreno"
        className={`order-4 scroll-mt-20${hideForAdmin}${only("ajustes-entreno")}`}
        header={page ? undefined : "Tu forma de entrenar"}
        footer="El descanso empieza solo al marcar una serie."
      >
        <div className="py-3 sep-b">
          <p className="mb-2 type-body">Vista del entrenamiento</p>
          <Tabs value={workoutView} onValueChange={(value) => {
            if (!user || (value !== "list" && value !== "focus")) return;
            void hapticSelection();
            setWorkoutViewState(setWorkoutView(user.id, value));
          }}>
            <TabsList className="w-full" aria-label="Vista del entrenamiento">
              <TabsTrigger value="list" className="flex-1" aria-controls={undefined}>Lista vertical</TabsTrigger>
              <TabsTrigger value="focus" className="flex-1" aria-controls={undefined}>Ejercicio a ejercicio</TabsTrigger>
            </TabsList>
          </Tabs>
        </div>
        {/* Solo cambia algo en pantallas anchas. */}
        <div className="hidden py-3 sep-b md:block">
          <p className="mb-2 type-body">Disposición de los ejercicios</p>
          <Tabs value={workoutLayout} onValueChange={(value) => {
            if (!user || (value !== "rows" && value !== "columns")) return;
            void hapticSelection();
            setWorkoutLayoutState(setWorkoutLayout(user.id, value));
          }}>
            <TabsList className="w-full" aria-label="Disposición de los ejercicios">
              <TabsTrigger value="rows" className="flex-1" aria-controls={undefined}>En filas</TabsTrigger>
              <TabsTrigger value="columns" className="flex-1" aria-controls={undefined}>En columnas</TabsTrigger>
            </TabsList>
          </Tabs>
        </div>
        <div className="group/row">
          <div className="py-3 group-[:not(:last-child)]/row:sep-b">
            <p className="mb-2 type-body">Descanso entre series</p>
            <Tabs
              value={String(restSeconds)}
              onValueChange={(value) => {
                if (!user) return;
                void hapticSelection();
                const saved = setWorkoutRestSeconds(user.id, Number(value));
                setRestSeconds(saved);
              }}
            >
              <TabsList className="w-full" aria-label="Descanso entre series">
                {REST_PRESETS.map((seconds) => (
                  // There is no TabsContent: drop the dangling aria-controls Radix would emit.
                  <TabsTrigger key={seconds} value={String(seconds)} className="px-1" aria-controls={undefined}>
                    {seconds >= 60 ? `${String(seconds / 60).replace(".", ",")} min` : `${seconds} s`}
                  </TabsTrigger>
                ))}
              </TabsList>
            </Tabs>
          </div>
        </div>
        <FieldRow label="Personalizado" htmlFor="settings-rest-custom">
          <Input
            id="settings-rest-custom"
            type="number"
            inputMode="numeric"
            enterKeyHint="done"
            min={15}
            max={600}
            step={5}
            value={restSeconds}
            onChange={(e) => setRestSeconds(Number(e.target.value) || 0)}
            onBlur={() => {
              if (!user) return;
              const saved = setWorkoutRestSeconds(user.id, restSeconds);
              setRestSeconds(saved);
            }}
            aria-label="Descanso personalizado, en segundos"
            className={rowInput}
          />
          <span className="shrink-0 type-body text-muted-foreground">segundos</span>
        </FieldRow>
      </ListGroup>

      <RestSoundSettings className={`order-4${hideForAdmin}${only("ajustes-entreno")}`} />

      {/* Password */}
      <div id="ajustes-contrasena" className={`order-5 scroll-mt-20 space-y-6${only("ajustes-contrasena")}`}>
        <ListGroup>
          <FieldRow label="Nueva" htmlFor="settings-new-password">
            <Input
              id="settings-new-password"
              type="password"
              autoComplete="new-password"
              enterKeyHint="next"
              aria-label="Nueva contraseña"
              value={newPassword}
              onChange={(e) => setNewPassword(e.target.value)}
              placeholder="Mínimo 6 caracteres"
              className={rowInput}
            />
          </FieldRow>
          <FieldRow label="Confirmar" htmlFor="settings-confirm-password">
            <Input
              id="settings-confirm-password"
              type="password"
              autoComplete="new-password"
              enterKeyHint="done"
              aria-label="Confirmar contraseña"
              value={confirmPassword}
              onChange={(e) => setConfirmPassword(e.target.value)}
              placeholder="Repite la contraseña"
              className={rowInput}
            />
          </FieldRow>
          <div className="py-3">
            <Button size="lg" className="w-full" disabled={changingPassword || newPassword.length < 6 || newPassword !== confirmPassword} onClick={() => void changePassword()}>
              {changingPassword ? "Cambiando…" : "Cambiar contraseña"}
            </Button>
          </div>
        </ListGroup>
        <LinkedAccounts />
      </div>

      {/* Subscription */}
      {(!campaign || consumerPlan !== "free") && <div id="ajustes-plan" className={`order-6 scroll-mt-20 flex-col gap-3${hideForAdmin}${only("ajustes-plan") || (wide ? " grid items-start xl:grid-cols-2 [&>section:not([aria-label^=Plan])]:order-last xl:[&>section:not([aria-label^=Plan])]:col-span-2" : " flex")}`}>
        <PlanCard
          title={`Plan ${planName}`}
          current
          status={isActive
            ? (subscriptionEnd
              ? `${subscriptionStatus === "trialing" ? "Prueba gratuita hasta el" : "Se renueva el"} ${new Date(subscriptionEnd).toLocaleDateString("es-ES", { day: "numeric", month: "long" })}`
              : subscriptionStatus === "trialing" ? "Prueba gratuita activa" : "Suscripción activa")
            : hasPaidAccess ? "Acceso activo (pago único)" : "Gratis"}
          perks={consumerPlan === "coach" ? TIERS.full.features : consumerPlan === "plus" ? TIERS.training.features : TIERS.free.features}
        >
          {/* Se cancela aquí mismo, sin portales: en iOS (§3.1.1) y también en la web. */}
          {isActive && (
            <div className="space-y-2 text-center">
              <Button variant="destructive" size="lg" className="w-full" disabled={cancelling} onClick={() => { void hapticNotify("warning"); setConfirmingCancel(true); }}>Cancelar suscripción</Button>
              <p className="type-footnote text-muted-foreground">Mantienes el acceso hasta el final del periodo que ya has pagado y no se te volverá a cobrar.</p>
            </div>
          )}
        </PlanCard>
        {hasPaidAccess && <ListGroup aria-label="Tu suscripción" footer={subscriptionFooter}>
          {hasPaidAccess && currentPlan ? (
            <ListRow title="Plan actual" value={iosNoPurchases ? planCycle : `${planCycle} (${planCyclePrice})`} />
          ) : null}
          {hasPaidAccess && !campaign ? (
            <ListRow
              title="Ver lo que has desbloqueado"
              chevron
              onClick={() => { void hapticTap(); window.dispatchEvent(new Event(OPEN_PLUS_WELCOME)); }}
            />
          ) : null}
          {!iosNoPurchases ? (
            <ListRow
              title="Gestionar suscripción"
              chevron={!loadingPortal}
              trailing={loadingPortal ? <Spinner size="sm" /> : undefined}
              onClick={() => { if (!loadingPortal) void handleManageSubscription(); }}
            />
          ) : null}
        </ListGroup>}

        <CancelPlusSheet open={confirmingCancel} busy={cancelling} onOpenChange={setConfirmingCancel} onCancel={(reason, message) => void cancelSubscription(reason, message)} />
        {hasPaidAccess && !campaign && <PlanCard title="Plan Free" current={false} status="Lo que conservas si cancelas" perks={TIERS.free.features} />}
        {offersPlus && (
          <PlusOffer userId={user?.id} name={plans.plusName} price={plans.plusPrice} kcal={kcal} friends={social.friends.map((friend) => friend.name)}>
            <Button size="lg" className="w-full" onClick={() => { void hapticTap(); onUpgrade?.("training"); }}>
              Probar {plans.plusName} 7 días gratis
            </Button>
          </PlusOffer>
        )}
      </div>}

      {/* Calendar */}
      {ENABLE_CALENDAR && <ListGroup
        className={`order-7${hideForAdmin}${only("ajustes-entreno")}`}
        header={
          <span className="inline-flex items-center gap-2">
            Google Calendar
            {gcalLoading ? <Spinner size="sm" /> : null}
          </span>
        }
        footer={gcalConnected ? undefined : "Sincroniza tus entrenos y comidas directamente en tu Google Calendar."}
      >
        {gcalConnected ? (
          <ListRow
            icon={<Check className="text-success" />}
            title="Conectado"
            subtitle={gcalLastSync ? `Última sync: ${new Date(gcalLastSync).toLocaleString("es-ES")}` : undefined}
          />
        ) : null}
        <ListRow
          icon={<CalendarClock className="text-muted-foreground" />}
          title="Horarios y disponibilidad"
          aria-label="Horarios y disponibilidad"
          chevron
          onClick={() => navigate("/my-schedule")}
        />
        {gcalConnected ? (
          <>
            <ListRow icon={<RefreshCw className="text-muted-foreground" />} title="Sincronizar" disabled={gcalLoading} onClick={handleSyncGoogle} />
            <ListRow
              icon={<Unplug className="text-destructive" />}
              title="Desconectar"
              destructive
              disabled={gcalLoading}
              onClick={handleDisconnectGoogle}
            />
          </>
        ) : (
          <ListRow
            icon={<Link2 />}
            title={<span className="text-primary">Conectar</span>}
            aria-label="Conectar Google Calendar"
            disabled={gcalLoading}
            onClick={handleConnectGoogle}
          />
        )}
      </ListGroup>}

      {/* Privacy & Data (RGPD) */}
      <div id="ajustes-privacidad"       className={`order-8 flex scroll-mt-20 flex-col gap-6${hideForAdmin}${only("ajustes-privacidad", "ajustes-legal")}`}>
        {!adminMode && user && page === "ajustes-privacidad" && (
          <ListGroup header="Notificaciones" footer="Recibirlas en el móvil se enciende y se apaga en la app del iPhone.">
            <NoticesRow userId={user.id} />
          </ListGroup>
        )}
        <ListGroup
          className={only("ajustes-privacidad").trim()}
          header="Lo que ven tus amigos"
        >
          {([
            ["name_public", "Nombre visible para tus amigos", "Si está apagado, ven tu inicial."],
            ["avatar_public", "Foto visible para tus amigos", "Si está apagado, ven tu inicial."],
          ] as const).map(([key, label, hint]) => (
            <ListRow
              key={key}
              title={label}
              subtitle={hint}
              trailing={
                <Switch
                  checked={privacy[key]}
                  onCheckedChange={(v) => { void hapticSelection(); void updatePrivacy(key, v); }}
                  aria-label={label}
                />
              }
            />
          ))}
          {showcase && ([
            ["medals_public", "Medallas visibles para tus amigos", "Las ven al tocar tu nombre."],
            ["routines_public", "Rutinas visibles para tus amigos", "Pueden verlas y guardárselas, sin tus kilos."],
            ["workouts_public", "Avisar a tus grupos cuando entrenas", "Solo dice qué sesión has hecho. Nunca tus kilos."],
          ] as const).filter(([key]) => showcase[key] !== undefined).map(([key, label, hint]) => (
            <ListRow key={key} title={label} subtitle={hint}
              trailing={<Switch checked={showcase[key] ?? false} onCheckedChange={(v) => { void hapticSelection(); void updateShowcase(key, v); }} aria-label={label} />} />
          ))}
        </ListGroup>
        {blocks.length > 0 && (
          <ListGroup className={only("ajustes-privacidad").trim()} header={SAFETY_COPY.list} footer="No os veis en los grupos ni pueden pedirte amistad.">
            {blocks.map((item) => <ListRow key={item.user_id} title={item.name} trailing={<Button type="button" variant="secondary" className="h-9 px-4" aria-label={`Desbloquear a ${item.name}`} onClick={() => void unblock(item.user_id)}>{SAFETY_COPY.unblock}</Button>} />)}
          </ListGroup>
        )}
        <ListGroup
          className={only("ajustes-privacidad").trim()}
          header="Tus datos"
          footer="Conforme al RGPD tienes derecho a acceder, portar y eliminar tus datos en cualquier momento."
        >
          <ListRow
            icon={<Download className="text-muted-foreground" />}
            title={exporting ? "Generando…" : "Exportar mis datos"}
            subtitle="Un archivo con todo lo que guardamos de ti."
            chevron={!exporting}
            trailing={exporting ? <Spinner size="sm" /> : undefined}
            onClick={() => { if (!exporting) void exportMyData(); }}
          />
          <ListRow
            icon={<FileText className="text-muted-foreground" />}
            title="Ver Política de Privacidad"
            subtitle="Qué datos tratamos y con qué base legal."
            chevron
            to="/legal/privacidad"
          />
        </ListGroup>
        <ListGroup id="ajustes-legal" className={`scroll-mt-20${only("ajustes-legal")}`} header={page ? undefined : "Legal"}
          footer="La IA prepara tu plan y analiza tus escáneres; tú decides qué haces con ello. No sustituye el consejo de un médico.">
          <ListRow title="Términos" chevron to="/legal/terminos" />
          <ListRow title="Cookies" chevron to="/legal/cookies" />
          <ListRow title="Aviso médico" chevron to="/legal/disclaimer-medico" />
          <ListRow title="Aviso legal" chevron to="/legal/aviso-legal" />
        </ListGroup>
      </div>

      {/* Cuentas en este dispositivo (solo apps nativas) */}
      <div id="ajustes-cuentas" className={`order-9${only("ajustes-cuentas")}`}>
        <AccountSwitcher currentId={user.id} />
      </div>

      {/* «Eliminar cuenta» (`deleteAccountPage` en la app): qué se borra, el botón rojo con confirmación y «Cerrar sesión». */}
      <div id="ajustes-eliminar" className={`order-10 flex flex-col gap-6${hideForAdmin}${only("ajustes-eliminar")}`}>
        <div className="flex flex-col items-center gap-2.5 py-1 text-center">
          <span aria-hidden="true" className="flex h-16 w-16 items-center justify-center rounded-full bg-destructive/15 text-destructive"><Trash2 className="h-7 w-7" strokeWidth={1.75} /></span>
          <h2 className="type-title2">Eliminar tu cuenta</h2>
          <p className="type-subhead text-muted-foreground">Esta acción es permanente y no se podrá deshacer.</p>
        </div>
        <section className="surface-card p-[18px]">
          <h3 className="type-headline">Qué se eliminará</h3>
          <ul className="mt-3 space-y-3">
            {["Tu perfil y configuración.", "Todos tus entrenos, progreso y récords.", "Tu histórico de nutrición.", "Tus escáneres y fotografías.", "La información de tu suscripción."].map((item) => (
              <li key={item} className="flex items-center gap-2.5 type-subhead"><Minus className="h-3.5 w-3.5 shrink-0 text-muted-foreground" strokeWidth={2.5} aria-hidden="true" />{item}</li>
            ))}
          </ul>
        </section>
        <div className="space-y-3">
          <Button variant="destructive" size="lg" className="w-full" onClick={() => { void hapticNotify("warning"); setConfirmingDelete(true); }}><Trash2 className="h-4 w-4" aria-hidden="true" />Eliminar cuenta</Button>
          <Button variant="secondary" size="lg" className="w-full" onClick={() => void leave()}><LogOut className="h-4 w-4" aria-hidden="true" />Cerrar sesión</Button>
        </div>
        <AlertDialog open={confirmingDelete} onOpenChange={setConfirmingDelete}>
          <AlertDialogContent>
            <AlertDialogHeader>
              <AlertDialogTitle>¿Eliminar tu cuenta?</AlertDialogTitle>
              <AlertDialogDescription asChild>
                <div className="space-y-3">
                  {isActive && (
                    <div className="space-y-1">
                      <p className="type-footnote font-semibold text-destructive">
                        {subscriptionStatus === "trialing"
                          ? "Tienes una prueba activa"
                          : "Tienes una suscripción activa"}
                      </p>
                      <p className="type-footnote text-foreground">
                        {subscriptionStatus === "trialing"
                          ? "Al eliminar la cuenta cancelas la prueba y pierdes el acceso de inmediato — aunque aún no se te haya cobrado."
                          : "Al eliminar la cuenta se cancela la suscripción y pierdes el acceso de inmediato, aunque hayas pagado hasta el final del periodo."}
                      </p>
                      {subscriptionEnd && (
                        <p className="type-caption1 text-muted-foreground">
                          Fecha prevista: {longDate(subscriptionEnd)}
                        </p>
                      )}
                    </div>
                  )}
                  <p className="type-footnote text-muted-foreground">
                    Esta acción elimina permanentemente tu cuenta, tus planes, tu progreso, tus fotos y tus mensajes. No se puede deshacer.
                  </p>
                </div>
              </AlertDialogDescription>
            </AlertDialogHeader>
            <AlertDialogFooter stacked>
              <AlertDialogCancel>Cancelar</AlertDialogCancel>
              <AlertDialogAction destructive onClick={deleteAccount} disabled={deleting}>
                {deleting ? "Eliminando…" : "Sí, eliminar cuenta"}
              </AlertDialogAction>
            </AlertDialogFooter>
          </AlertDialogContent>
        </AlertDialog>
      </div>
      </div>
    </div>
  );
};

export default SettingsPanel;
