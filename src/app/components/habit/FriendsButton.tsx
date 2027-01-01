import { useState } from "react";
import { Users } from "lucide-react";
import { useFriends } from "@/app/components/habit/Friends";
import FriendGroups from "@/app/components/habit/FriendGroups";
import { directGroup, knownGroups, type FriendGroup } from "@/shared/lib/friendGroups";
import { unreadLine, useGroupChats } from "@/shared/lib/groupChat";
import { hapticSelection } from "@/shared/lib/native";

type Direct = { group: FriendGroup; onClose: () => void; onAll: () => void };
/** Solo se monta al abrirlo: ahí se leen tus amigos. */
const DirectGroup = ({ userId, direct, onOpenFriend }: { userId: string; direct: Direct; onOpenFriend: (id: string) => void }) =>
  <FriendGroups social={useFriends()} userId={userId} direct={direct} onOpenFriend={onOpenFriend} />;

/** Tus amigos y tu grupo, arriba en todas las pestañas (`FriendsButton` en la app): un toque y estás en el chat. */
export default function FriendsButton({ userId, onOpenPage }: { userId: string; /** La página «Amigos»; con `id`, comparándote con él. */ onOpenPage: (id?: string) => void }) {
  const unread = unreadLine(useGroupChats() ?? []);
  const [group, setGroup] = useState<FriendGroup | null>(null);
  return (
    <>
      <button type="button" aria-label={unread.count ? `Amigos y grupos, ${unread.text}` : "Amigos y grupos"}
        onClick={() => { void hapticSelection(); const direct = directGroup(knownGroups(), unread.groups); if (direct) setGroup(direct); else onOpenPage(); }}
        className="relative flex h-11 w-11 shrink-0 items-center justify-center rounded-full text-foreground transition-opacity active:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
        <Users className="h-[22px] w-[22px]" strokeWidth={1.75} aria-hidden="true" />
        {unread.count > 0 && <span aria-hidden="true" className="absolute right-1.5 top-1.5 h-3 w-3 rounded-full border-2 border-background bg-[hsl(var(--brand))]" />}
      </button>
      {group && <DirectGroup userId={userId} onOpenFriend={onOpenPage} direct={{ group, onClose: () => setGroup(null), onAll: () => onOpenPage() }} />}
    </>
  );
}
