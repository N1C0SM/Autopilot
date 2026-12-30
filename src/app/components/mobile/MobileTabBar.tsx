import type { ComponentType } from "react";
import { NutritionIcon, NutritionIconFill, ProgressIcon, ProgressIconFill, StrengthIcon, StrengthIconFill, TodayIcon, TodayIconFill } from "@/app/components/mobile/tabIcons";
import type { UserSection } from "@/app/components/UserSidebar";
import FloatingMobileNav from "@/app/components/mobile/FloatingMobileNav";

export type MobileTab = UserSection | "progress";

interface Props {
  active: MobileTab;
  onChange: (tab: MobileTab) => void;
  lockedTabs?: MobileTab[];
  /** Tabs not offered at all (e.g. chat while Coach is hidden in Admin). */
  hiddenTabs?: MobileTab[];
  /** Con Plus, Nutrición es una pestaña más, entre Entreno y Progreso. */
  nutrition?: boolean;
}

/** Navegación móvil web: [Hoy, Entreno, Progreso]; con Plus, también Nutrición. Ajustes se abre con tu foto, arriba. */
type TabIcon = ComponentType<{ className?: string; strokeWidth?: number | string }>;
// Los mismos dibujos que la app (`nav-*`): de línea y, el elegido, macizo.
export const TABS: { key: MobileTab; label: string; icon: TabIcon; activeIcon?: TabIcon }[] = [
  { key: "home", label: "Hoy", icon: TodayIcon, activeIcon: TodayIconFill },
  { key: "training", label: "Entreno", icon: StrengthIcon, activeIcon: StrengthIconFill },
  { key: "progress", label: "Progreso", icon: ProgressIcon, activeIcon: ProgressIconFill },
];

/** Solo con acceso a nutrición (`AppSection.tabs(nutrition:)` en la app). */
const NUTRITION_TAB: (typeof TABS)[number] = { key: "nutrition", label: "Nutrición", icon: NutritionIcon, activeIcon: NutritionIconFill };
export const PLUS_TABS = TABS.flatMap((tab) => (tab.key === "training" ? [tab, NUTRITION_TAB] : [tab]));

const MobileTabBar = ({ active, onChange, lockedTabs = [], hiddenTabs = [], nutrition = false }: Props) => {
  return (
    <FloatingMobileNav
      className="mobile-tabbar"
      active={active}
      items={(nutrition ? PLUS_TABS : TABS).filter((tab) => !hiddenTabs.includes(tab.key)).map((tab) => ({ ...tab, locked: lockedTabs.includes(tab.key) }))}
      label="Navegación principal"
      onChange={(tab) => onChange(tab as MobileTab)}
    />
  );
};

export default MobileTabBar;