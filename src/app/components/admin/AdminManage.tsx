import { Button } from "@/shared/components/ui/button";
import { ListGroup, ListRow } from "@/shared/components/ui/list";
import { ADMIN_NAV_GROUPS } from "@/app/components/admin/adminNav";
import type { AdminSection } from "@/app/pages/Admin";
import { openAccountPicker } from "@/shared/lib/accounts";
import { hapticTap } from "@/shared/lib/native";
import { supportsMultipleAccounts } from "@/shared/lib/platform";

interface Props {
  onNavigate: (section: AdminSection) => void;
  onTrain: () => void;
  onSignOut: () => void;
}

/** Admin → Gestionar en el móvil (`AdminManageView` en la app): todo lo demás, como Ajustes, con una línea que dice qué hay dentro. */
const AdminManage = ({ onNavigate, onTrain, onSignOut }: Props) => (
  <div className="mx-auto w-full max-w-3xl space-y-6">
    <Button size="lg" className="w-full" onClick={() => { void hapticTap(); onTrain(); }}>Entrenar</Button>
    {ADMIN_NAV_GROUPS.slice(1).map((group) => (
      <ListGroup key={group.label} header={group.label}>
        {group.items.map((item) => (
          <ListRow key={item.section} title={item.title} subtitle={item.hint} chevron onClick={() => onNavigate(item.section)} />
        ))}
      </ListGroup>
    ))}
    <ListGroup>
      {supportsMultipleAccounts() && <ListRow title="Cambiar de cuenta" onClick={openAccountPicker} />}
      <ListRow title="Cerrar sesión" destructive onClick={onSignOut} />
    </ListGroup>
  </div>
);

export default AdminManage;
