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
}

/** Navegación móvil web; Entrenar se abre desde Inicio, no como pestaña. */
type TabIcon = ComponentType<{ className?: string; strokeWidth?: number | string }>;
// Los mismos símbolos que la app (sun.max, figure.strengthtraining.traditional, fork.knife, chart.bar).
export const TABS: { key: MobileTab; label: string; icon: TabIcon; activeIcon?: TabIcon }[] = [
  { key: "home", label: "Hoy", icon: TodayIcon, activeIcon: TodayIconFill },
  { key: "library", label: "Ejercicios", icon: StrengthIcon, activeIcon: StrengthIconFill },
  { key: "nutrition", label: "Nutrición", icon: NutritionIcon, activeIcon: NutritionIconFill },
  { key: "progress", label: "Progreso", icon: ProgressIcon, activeIcon: ProgressIconFill },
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