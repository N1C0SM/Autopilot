import { ManageIcon, ManageIconFill, TodayIcon, TodayIconFill, UsersIcon, UsersIconFill } from "@/app/components/mobile/tabIcons";
import type { AdminSection } from "@/app/pages/Admin";
import FloatingMobileNav from "@/app/components/mobile/FloatingMobileNav";

interface Props {
  section: AdminSection;
  onNavigate: (s: AdminSection) => void;
}

/** Tres pestañas, como en la app de entrenar (`AppSection.adminTabs` en el iPhone). */
const TABS = [
  { key: "dashboard", label: "Hoy", icon: TodayIcon, activeIcon: TodayIconFill },
  { key: "users", label: "Usuarios", icon: UsersIcon, activeIcon: UsersIconFill },
  { key: "manage", label: "Gestionar", icon: ManageIcon, activeIcon: ManageIconFill },
];

/** La pestaña a la que pertenece una sección: los avisos se abren desde Hoy; lo demás, desde Gestionar. */
export const adminTabOf = (section: AdminSection): AdminSection =>
  section === "dashboard" || section === "alerts" ? "dashboard" : section === "users" ? "users" : "manage";

/** Barra de navegación inferior del panel admin (solo pantallas estrechas). */
const AdminMobileNav = ({ section, onNavigate }: Props) => (
  <FloatingMobileNav
    className="admin-mobile-nav"
    active={adminTabOf(section)}
    items={TABS}
    label="Navegación principal de administración"
    onChange={(key) => onNavigate(key as AdminSection)}
  />
);

export default AdminMobileNav;
