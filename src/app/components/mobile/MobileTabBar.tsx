import { Home, Dumbbell, UtensilsCrossed, ChartLine, type LucideIcon } from "lucide-react";
import type { UserSection } from "@/app/components/UserSidebar";
import FloatingMobileNav from "@/app/components/mobile/FloatingMobileNav";

export type MobileTab = UserSection | "progress";

interface Props {
  active: MobileTab;
  onChange: (tab: MobileTab) => void;
  lockedTabs?: MobileTab[];
  /** Tabs not offered at all (e.g. chat while Coach is hidden in Admin). */
  hiddenTabs?: MobileTab[];
}

const HomeFill = ({ className }: { className?: string }) => (
  <svg className={className} viewBox="0 0 24 24" fill="currentColor">
    <path d="M10 20v-6h4v6h5v-8h3L12 3 2 12h3v8z" />
  </svg>
);

/** Navegación móvil web; Entrenar se abre desde Inicio, no como pestaña. */
export const TABS: { key: MobileTab; label: string; icon: LucideIcon; activeIcon?: typeof HomeFill }[] = [
  { key: "home", label: "Hoy", icon: Home, activeIcon: HomeFill },
  { key: "library", label: "Ejercicios", icon: Dumbbell },
  // Los mismos símbolos que la app (SF Symbols fork.knife y chart.line.uptrend.xyaxis).
  { key: "nutrition", label: "Nutrición", icon: UtensilsCrossed },
  { key: "progress", label: "Progreso", icon: ChartLine },
];

const ITEMS = TABS.map((tab) => ({ ...tab }));

const MobileTabBar = ({ active, onChange, lockedTabs = [], hiddenTabs = [] }: Props) => {
  return (
    <FloatingMobileNav
      className="mobile-tabbar"
      active={active}
      items={ITEMS.filter((tab) => !hiddenTabs.includes(tab.key)).map((tab) => ({ ...tab, locked: lockedTabs.includes(tab.key) }))}
      label="Navegación principal"
      layoutId="client-mobile-tab"
      onChange={(tab) => onChange(tab as MobileTab)}
    />
  );
};

export default MobileTabBar;