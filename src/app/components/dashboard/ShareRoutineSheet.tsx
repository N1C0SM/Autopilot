import { useEffect, useState } from "react";
import { Check, Link2 } from "lucide-react";
import { toast } from "sonner";
import { Button } from "@/shared/components/ui/button";
import { Drawer, DrawerContent, DrawerDescription, DrawerHeader, DrawerTitle } from "@/shared/components/ui/drawer";
import { AddFriendCard, FriendFace, FriendRequests, useFriends } from "@/app/components/habit/Friends";
import { supabase } from "@/shared/integrations/supabase/client";
import { type FriendGroup, loadGroups } from "@/shared/lib/friendGroups";
import { hapticNotify, hapticTap } from "@/shared/lib/native";
import type { LibraryRoutine } from "@/shared/lib/routineLibrary";
import { createRoutineLink, routineLinkText, shareRoutine, shareRoutineWithGroup, type RoutineFriend } from "@/shared/lib/routineShares";

const db = supabase as unknown as Parameters<typeof shareRoutine>[0];

/** Para quien no es tu amigo: un enlace que abre cualquiera con la app. Se prepara al abrir para que salga al tocar. */
const LinkButton = ({ routine }: { routine: LibraryRoutine }) => {
  const [code, setCode] = useState<string | null>(null);
  useEffect(() => { let on = true; void createRoutineLink(db, routine).then((value) => { if (on) setCode(value); }); return () => { on = false; }; }, [routine]);
  if (!code) return null;
  const send = async () => {
    void hapticTap();
    const text = routineLinkText(routine.name, code);
    try {
      if (navigator.share) await navigator.share({ text });
      else { await navigator.clipboard.writeText(text); toast.success("Enlace copiado"); }
    } catch (error) {
      if ((error as Error)?.name !== "AbortError") toast.error("No se pudo compartir. Inténtalo de nuevo.");
    }
  };
  return (
    <div className="px-5 pb-6">
      <Button type="button" variant="secondary" size="lg" className="w-full" onClick={() => void send()}><Link2 className="h-4 w-4" aria-hidden="true" /> Mandar un enlace</Button>
      <p className="mt-2 text-center type-footnote text-muted-foreground">Vale para cualquiera que tenga Autopilot.</p>
    </div>
  );
};

/** Pasarle una rutina a un grupo o a un amigo: un botón en cada uno (`ShareRoutineSheet` en la app). */
const Friends = ({ routine, shared, onSent }: { routine: LibraryRoutine; shared: readonly RoutineFriend[]; onSent?: () => void }) => {
  const social = useFriends();
  const { friends, faces, loaded } = social;
  const [sent, setSent] = useState<string[]>([]);
  const [groups, setGroups] = useState<FriendGroup[]>([]);
  // Solo los que tienen a alguien más dentro.
  useEffect(() => { let on = true; void loadGroups().then((list) => { if (on) setGroups((list ?? []).filter((g) => g.joined && g.people.length > 1)); }); return () => { on = false; }; }, []);
  const send = async (id: string, group = false) => {
    void hapticTap();
    // Responde al tocar; si falla, se deshace y se dice.
    setSent((list) => [...list, id]);
    if (await (group ? shareRoutineWithGroup : shareRoutine)(db, id, routine)) { void hapticNotify("success"); onSent?.(); return; }
    setSent((list) => list.filter((item) => item !== id));
    void hapticNotify("error");
    toast.error("No se pudo enviar. Inténtalo de nuevo.");
  };
  if (!loaded) return <p role="status" className="px-5 pb-6 type-subhead text-muted-foreground">Buscando a tus amigos…</p>;
  if (friends.length === 0 && groups.length === 0) return (
    <div className="space-y-4 px-5 pb-6">
      <p className="type-subhead text-muted-foreground">Si añades a un amigo, se la pasas sin enlace.</p>
      {social.username && <><FriendRequests social={social} /><AddFriendCard social={social} /></>}
    </div>
  );
  return (
    <ul className="max-h-[50dvh] overflow-y-auto px-5 pb-6">
      {groups.map((group) => (
        <li key={group.id} className="flex min-h-[60px] items-center gap-3 [&+li]:sep-t">
          <FriendFace name={group.name} url={group.photo_url} size={40} />
          <span className="min-w-0 flex-1"><span className="block truncate type-headline">{group.name}</span><span className="block type-footnote text-muted-foreground">Sale en su chat</span></span>
          {sent.includes(group.id)
            ? <span role="status" className="flex min-h-11 items-center gap-1.5 type-subhead font-semibold text-muted-foreground"><Check className="h-4 w-4" aria-hidden="true" />Enviada</span>
            : <Button type="button" className="h-11 px-5" aria-label={`Enviar a todo el grupo ${group.name}`} onClick={() => void send(group.id, true)}>Enviar</Button>}
        </li>
      ))}
      {friends.map((friend) => {
        const known = shared.find((item) => item.friend_id === friend.friend_id && item.routine_key === routine.id);
        return (
        <li key={friend.friend_id} className="flex min-h-[60px] items-center gap-3 [&+li]:sep-t">
          <FriendFace name={friend.name} url={faces.find((face) => face.friend_id === friend.friend_id)?.avatar_url} size={40} />
          <span className="min-w-0 flex-1 truncate type-headline">{friend.name}</span>
          {known?.accepted ? <span className="type-subhead text-muted-foreground">Ya la tenéis los dos</span> : known || sent.includes(friend.friend_id)
            ? <span role="status" className="flex min-h-11 items-center gap-1.5 type-subhead font-semibold text-muted-foreground"><Check className="h-4 w-4" aria-hidden="true" />Enviada</span>
            : <Button type="button" className="h-11 px-5" aria-label={`Enviar a ${friend.name}`} onClick={() => void send(friend.friend_id)}>Enviar</Button>}
        </li>
        );
      })}
    </ul>
  );
};

const ShareRoutineSheet = ({ routine, shared = [], onSent, onClose }: {
  routine: LibraryRoutine | null;
  /** Con quién la tienes ya y a quién se la has pasado. */
  shared?: readonly RoutineFriend[];
  onSent?: () => void;
  onClose: () => void;
}) => (
  <Drawer open={routine !== null} onOpenChange={(open) => { if (!open) onClose(); }}>
    <DrawerContent className="mx-auto max-w-md">
      <DrawerHeader className="px-5 pt-4 text-left">
        <DrawerTitle>{`Compartir «${routine?.name ?? ""}»`}</DrawerTitle>
        <DrawerDescription>La guarda en sus rutinas con un toque. Tus kilos no se envían.</DrawerDescription>
      </DrawerHeader>
      {routine && <><LinkButton routine={routine} /><Friends routine={routine} shared={shared} onSent={onSent} /></>}
    </DrawerContent>
  </Drawer>
);

export default ShareRoutineSheet;
