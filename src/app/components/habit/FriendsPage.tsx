import { useEffect, useState } from "react";
import { FriendsPanel, myRanks, type useFriends } from "@/app/components/habit/Friends";
import { friendToOpen, openFriendNext } from "@/shared/lib/friendGroups";
import FriendGroups from "@/app/components/habit/FriendGroups";
import FriendVersus from "@/app/components/habit/FriendVersus";

/** La página «Amigos» de Ajustes: el ranking y, al tocar a alguien, tú contra él. */
export default function FriendsPage({ userId, social }: { userId: string; social: ReturnType<typeof useFriends> }) {
  const [rival, setRival] = useState<string | null>(friendToOpen);
  useEffect(() => openFriendNext(null), []);
  const [ranks, setRanks] = useState<Record<string, number>>({});
  useEffect(() => { let active = true; void myRanks(userId).then((value) => { if (active) setRanks(value); }); return () => { active = false; }; }, [userId]);
  const open = (id: string) => { setRival(id); window.scrollTo({ top: 0 }); };
  return rival
    ? <FriendVersus id={rival} ranks={ranks} social={social} onBack={() => setRival(null)} />
    : <FriendsPanel social={social} onOpen={open} groups={<FriendGroups social={social} userId={userId} onOpenFriend={open} />} />;
}
