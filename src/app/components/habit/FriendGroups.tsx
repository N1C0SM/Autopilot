import { useCallback, useEffect, useRef, useState } from "react";
import { Check, ChevronRight, Plus } from "lucide-react";
import { toast } from "sonner";
import ResponsiveSheet from "@/app/components/dashboard/ResponsiveSheet";
import { FriendFace, RankingCard, type useFriends } from "@/app/components/habit/Friends";
import { Button } from "@/shared/components/ui/button";
import { answerGroup, GROUP_COPY, groupInvite, groupPlace, groupWaiting, leaveGroup, loadGroups, saveGroup, type FriendGroup } from "@/shared/lib/friendGroups";
import { hapticNotify, hapticSelection, hapticTap } from "@/shared/lib/native";
import { cn } from "@/shared/lib/utils";

type Social = ReturnType<typeof useFriends>;

/** Nombre y quién entra: el mismo sitio para crear y para editar (`GroupEditor` en la app). */
function GroupEditor({ group, social, onSaved }: { group: FriendGroup | null; social: Social; onSaved: () => Promise<void> }) {
  const [name, setName] = useState(group?.name ?? "");
  // Los que están: amigos tuyos o no. Quien no lleva el grupo solo puede sumar.
  const inside = group ? [...group.people.filter((p) => !p.is_me).map((p) => p.user_id), ...group.waiting] : [];
  const [picked, setPicked] = useState<string[]>(inside);
  const [busy, setBusy] = useState(false);
  const rows = [
    ...social.friends.map((f) => ({ id: f.friend_id, name: f.name, url: social.faces.find((face) => face.friend_id === f.friend_id)?.avatar_url })),
    ...(group?.people ?? []).filter((p) => !p.is_me && !social.friends.some((f) => f.friend_id === p.user_id)).map((p) => ({ id: p.user_id, name: p.name, url: p.avatar_url })),
  ];
  const save = async () => {
    if (busy || !name.trim()) return;
    setBusy(true);
    const answer = await saveGroup(group, name.trim(), picked);
    if (answer === "ok") { void hapticNotify("success"); await onSaved(); return; }
    setBusy(false);
    void hapticNotify("error");
    toast.error(answer === "limit" ? GROUP_COPY.limit : GROUP_COPY.failed);
  };
  return (
    <form className="flex min-h-0 flex-1 flex-col gap-4 pb-6" onSubmit={(event) => { event.preventDefault(); void save(); }}>
      {(!group || group.mine) && (
        <label className="block"><span className="mb-2 block type-footnote text-muted-foreground">{GROUP_COPY.name}</span>
          <input value={name} maxLength={30} onChange={(event) => setName(event.target.value)} placeholder={GROUP_COPY.placeholder} autoComplete="off" className="h-12 w-full rounded-[14px] bg-secondary px-4 type-body placeholder:text-muted-foreground" />
        </label>
      )}
      <ul className="surface-card min-h-0 overflow-y-auto px-4">
        {rows.map((row, i) => {
          const on = picked.includes(row.id), fixed = inside.includes(row.id) && !group?.mine;
          return (
            <li key={row.id} className={cn(i > 0 && "sep-t")}>
              <button type="button" role="checkbox" aria-checked={on} disabled={fixed} onClick={() => { void hapticSelection(); setPicked(on ? picked.filter((id) => id !== row.id) : [...picked, row.id]); }}
                className="flex min-h-[60px] w-full items-center gap-3 text-left active:opacity-60 disabled:opacity-50">
                <FriendFace name={row.name.replace("@", "")} url={row.url} />
                <span className="min-w-0 flex-1 truncate type-body font-semibold">{row.name}</span>
                {group?.waiting.includes(row.id) && on && <span className="type-footnote text-muted-foreground">Sin responder</span>}
                <span aria-hidden="true" className={cn("flex h-7 w-7 items-center justify-center rounded-[9px]", on ? "bg-[hsl(var(--brand))] text-black" : "bg-foreground/10")}>{on && <Check className="h-4 w-4" strokeWidth={3} />}</span>
              </button>
            </li>
          );
        })}
      </ul>
      <Button type="submit" className="h-12 w-full" disabled={busy || !name.trim() || (!group && !picked.length)}>{group ? "Guardar" : "Crear grupo"}</Button>
    </form>
  );
}

/** Tus grupos en Amigos: invitaciones, cómo vas en cada uno y crear otro (`FriendGroupsSection` en la app). */
export default function FriendGroups({ social, onOpenFriend }: { social: Social; onOpenFriend: (id: string) => void }) {
  const [groups, setGroups] = useState<FriendGroup[] | null>(null);
  const [openId, setOpenId] = useState<string | null>(null);
  const [editing, setEditing] = useState<"new" | "edit" | null>(null);
  const load = useCallback(async () => { const next = await loadGroups(); if (next) setGroups(next); }, []);
  useEffect(() => { void load(); }, [load]);
  // Al cerrar, la hoja conserva lo que enseñaba mientras se va.
  const last = useRef<FriendGroup | null>(null);
  const open = groups?.find((g) => g.id === openId) ?? null;
  if (open) last.current = open;
  const shown = open ?? last.current;
  if (!groups) return null;

  const invites = groups.filter((g) => !g.joined), mine = groups.filter((g) => g.joined);
  if (!invites.length && !mine.length && !social.friends.length) return null;
  const answer = async (group: FriendGroup, accept: boolean) => {
    void hapticTap();
    setGroups(accept ? groups.map((g) => (g.id === group.id ? { ...g, joined: true } : g)) : groups.filter((g) => g.id !== group.id));
    if (await answerGroup(group.id, accept)) { if (accept) { void hapticNotify("success"); void load(); } return; }
    setGroups(groups);
    void hapticNotify("error");
    toast.error("No se pudo responder. Inténtalo de nuevo.");
  };
  const leave = async (group: FriendGroup) => {
    if (!window.confirm(`¿Salir de «${group.name}»?`)) return;
    setOpenId(null);
    setGroups(groups.filter((g) => g.id !== group.id));
    if (!(await leaveGroup(group.id))) { setGroups(groups); toast.error(GROUP_COPY.failed); }
  };
  return (
    <>
      {invites.map((group) => (
        <section key={group.id} aria-label={`Invitación a ${group.name}`} className="surface-card p-4">
          <h3 className="type-title3">{group.name}</h3>
          <p className="mt-1 type-subhead text-muted-foreground">{groupInvite(group)}</p>
          <span className="mt-3 grid grid-cols-2 gap-2">
            <Button type="button" variant="secondary" className="h-11" onClick={() => void answer(group, false)}>Ahora no</Button>
            <Button type="button" className="h-11" onClick={() => void answer(group, true)}>Entrar</Button>
          </span>
        </section>
      ))}
      <section aria-label={GROUP_COPY.title} className="surface-card px-4 pb-1 pt-4">
        <h3 className="type-title3">{GROUP_COPY.title}</h3>
        {!mine.length && <p className="mt-1 type-subhead text-muted-foreground">{GROUP_COPY.hint}</p>}
        <ul className="mt-1">
          {mine.map((group) => (
            <li key={group.id} className="sep-b">
              <button type="button" onClick={() => { void hapticSelection(); setOpenId(group.id); }} className="flex min-h-[64px] w-full items-center gap-3 text-left active:opacity-60">
                <span className="min-w-0 flex-1"><span className="block truncate type-body font-semibold">{group.name}</span><span className="block type-footnote text-muted-foreground">{groupPlace(group)}</span></span>
                <span aria-hidden="true" className="flex -space-x-2">{group.people.slice(0, 3).map((p) => <span key={p.user_id} className="rounded-full ring-2 ring-card"><FriendFace name={p.name.replace("@", "")} url={p.avatar_url} size={28} /></span>)}</span>
                <ChevronRight className="h-4 w-4 shrink-0 text-muted-foreground/60" strokeWidth={2.5} aria-hidden="true" />
              </button>
            </li>
          ))}
        </ul>
        {social.friends.length > 0 && (
          <button type="button" onClick={() => { void hapticTap(); setEditing("new"); }} className="flex min-h-[52px] w-full items-center gap-3 text-left active:opacity-60">
            <span className="flex-1 type-body">{GROUP_COPY.create}</span><Plus className="h-5 w-5" strokeWidth={2} aria-hidden="true" />
          </button>
        )}
      </section>
      <ResponsiveSheet open={!!open && editing === null} onOpenChange={(on) => { if (!on) setOpenId(null); }} title={shown?.name ?? ""}>
        {shown && (
          <div className="flex min-h-0 flex-col gap-4 overflow-y-auto pb-6">
            {shown.people.length > 1
              ? <RankingCard ranking={shown.people.map((p) => ({ ...p, name: p.name }))} faces={shown.people.map((p) => ({ friend_id: p.user_id, name: p.name, avatar_url: p.avatar_url, is_me: p.is_me, visible: true }))}
                  opens={(id) => social.friends.some((f) => f.friend_id === id)} onOpen={(id) => { setOpenId(null); onOpenFriend(id); }} />
              : <p className="type-subhead text-muted-foreground">{groupPlace(shown)}. El ranking empieza cuando entre alguien más.</p>}
            {shown.waiting.length > 0 && <p className="px-1 type-footnote text-muted-foreground">{groupWaiting(shown.waiting.length)}</p>}
            <Button type="button" variant="secondary" size="lg" className="w-full" onClick={() => { void hapticTap(); setEditing("edit"); }}>{shown.mine ? GROUP_COPY.edit : GROUP_COPY.invite}</Button>
            <Button type="button" variant="ghost" size="lg" className="w-full text-destructive" onClick={() => void leave(shown)}>{GROUP_COPY.leave}</Button>
          </div>
        )}
      </ResponsiveSheet>
      <ResponsiveSheet open={editing !== null} onOpenChange={(on) => { if (!on) setEditing(null); }} title={editing === "new" ? "Grupo nuevo" : shown?.mine ? GROUP_COPY.edit : GROUP_COPY.invite}>
        {editing && <GroupEditor group={editing === "edit" ? shown : null} social={social} onSaved={async () => { await load(); setEditing(null); }} />}
      </ResponsiveSheet>
    </>
  );
}
