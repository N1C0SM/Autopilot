import type { ComponentType } from "react";
import { ProgressIcon, ProgressIconFill, StrengthIcon, StrengthIconFill, TodayIcon, TodayIconFill } from "@/app/components/mobile/tabIcons";
import { Settings } from "lucide-react";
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

/** Navegación móvil web: [Hoy, Entreno, Progreso, Ajustes]. */
type TabIcon = ComponentType<{ className?: string; strokeWidth?: number | string }>;
// Los mismos símbolos que la app (sun.max, figure.strengthtraining.traditional, fork.knife, chart.bar).
export const TABS: { key: MobileTab; label: string; icon: TabIcon; activeIcon?: TabIcon }[] = [
  { key: "home", label: "Hoy", icon: TodayIcon, activeIcon: TodayIconFill },
  { key: "training", label: "Entreno", icon: StrengthIcon, activeIcon: StrengthIconFill },
  { key: "progress", label: "Progreso", icon: ProgressIcon, activeIcon: ProgressIconFill },
  { key: "settings", label: "Ajustes", icon: Settings },
];

const ITEMS = TABS.map((tab) => ({ ...tab }));

const MobileTabBar = ({ active, onChange, lockedTabs = [], hiddenTabs = [] }: Props) => {
  return (
    <FloatingMobileNav
      className="mobile-tabbar"
      active={active}
      items={ITEMS.filter((tab) => !hiddenTabs.includes(tab.key)).map((tab) => ({ ...tab, locked: lockedTabs.includes(tab.key) }))}
      label="Navegación principal"
      onChange={(tab) => onChange(tab as MobileTab)}
    />
  );
};

export default MobileTabBar;