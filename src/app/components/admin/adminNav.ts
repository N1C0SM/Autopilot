import { LayoutDashboard, Users, UserCog, Dumbbell, SlidersHorizontal, Mail, Globe, CreditCard, MailOpen, Target, FileText, FolderOpen, Layers, UserCircle, Route, TrendingUp, Bell, ListChecks, Wallet, Images, MessageSquare } from "lucide-react";
import type { AdminSection } from "@/app/pages/Admin";

export type AdminNavItem = { title: string; section: AdminSection; icon: typeof LayoutDashboard; hint?: string };

/**
 * Única lista de secciones de Admin (`AppSection.adminGroups` en la app). En ancho es la barra lateral; en el móvil, el
 * primer grupo son las pestañas y el resto vive en «Gestionar», con una línea que dice para qué sirve cada una.
 */
export const ADMIN_NAV_GROUPS: { label: string; items: AdminNavItem[] }[] = [
  { label: "Cada día", items: [
    { title: "Hoy", section: "dashboard", icon: LayoutDashboard },
    { title: "Usuarios", section: "users", icon: Users },
    { title: "Avisos", section: "alerts", icon: Bell },
  ] },
  { label: "Entrenamiento", items: [
    { title: "Rutinas", section: "routines", icon: ListChecks, hint: "Las de Comunidad y las que envía la gente" },
    { title: "Ejercicios", section: "exercises", icon: Dumbbell, hint: "Fichas, fotos y animaciones" },
    { title: "Reglas", section: "rules", icon: SlidersHorizontal, hint: "Cómo se crean las rutinas" },
    { title: "Físicos", section: "physiques", icon: Target, hint: "Los objetivos que se pueden elegir" },
  ] },
  { label: "Negocio", items: [
    { title: "Crecimiento", section: "acquisition", icon: TrendingUp, hint: "De dónde llegan y cuánto dejan" },
    { title: "Dinero", section: "money", icon: Wallet, hint: "Lo que te queda cada mes" },
    { title: "Sugerencias", section: "feedback", icon: MessageSquare, hint: "Lo que pide la gente y por qué cancela" },
    { title: "Planes y precios", section: "products", icon: Layers, hint: "Gratis, Plus y Coach" },
    { title: "Pagos", section: "payments", icon: CreditCard, hint: "De prueba o reales" },
    { title: "Recordatorios de pago", section: "reminders", icon: Mail, hint: "Correos a quien no ha pagado" },
    { title: "Roadmap", section: "roadmap", icon: Route, hint: "Lo que falta para lanzar" },
  ] },
  { label: "Web y correos", items: [
    { title: "Página web", section: "landing", icon: Globe, hint: "Textos, fotos y claves de IA" },
    { title: "Iconos y fotos", section: "look", icon: Images, hint: "El icono de la app y las fotos de perfil" },
    { title: "Blog", section: "blog", icon: FileText, hint: "Artículos" },
    { title: "Libros", section: "drive", icon: FolderOpen, hint: "Tus archivos y los que se venden" },
    { title: "Correos", section: "emails", icon: MailOpen, hint: "Los que envía la app" },
  ] },
  { label: "Equipo", items: [
    { title: "Entrenadores", section: "trainers", icon: UserCog, hint: "Quién puede llevar clientes" },
    { title: "Mi cuenta", section: "account", icon: UserCircle, hint: "Tu perfil y tus datos" },
  ] },
];
