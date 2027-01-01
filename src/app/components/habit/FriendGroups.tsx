import { useCallback, useEffect, useRef, useState } from "react";
import { Check, ChevronRight, MoreHorizontal, Plus, X } from "lucide-react";
import { toast } from "sonner";
import ResponsiveSheet from "@/app/components/dashboard/ResponsiveSheet";
import { FriendFace, RankingCard, SocialPlusCard, type useFriends } from "@/app/components/habit/Friends";
import GroupChat from "@/app/components/habit/GroupChat";
import GroupMuscles from "@/app/components/habit/GroupMuscles";
import ReportSheet, { askToBlock, type ReportTarget } from "@/app/components/habit/ReportSheet";
import { loadBoard, type RankBoard } from "@/shared/lib/friendRanking";
import { SAFETY_COPY } from "@/shared/lib/safety";
import { Tabs, TabsList, TabsTrigger } from "@/shared/components/ui/tabs";
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuTrigger } from "@/shared/components/ui/dropdown-menu";
import { Button } from "@/shared/components/ui/button";
import { ADD_ANSWERS } from "@/shared/lib/friendInvites";
import { answerGroup, askGroupFriend, GROUP_COPY, groupInvite, groupPlace, inviteToGroup, knownGroups, leaveGroup, loadGroups, saveGroup, setAdmin, type FriendGroup } from "@/shared/lib/friendGroups";
import { CHAT_COPY, lastLine, muteGroup, refreshGroupChats, useGroupChats } from "@/shared/lib/groupChat";
import { hapticNotify, hapticSelection, hapticTap } from "@/shared/lib/native";
import { uploadRoutineCover } from "@/shared/lib/routineCover";
import { cn } from "@/shared/lib/utils";

type Social = ReturnType<typeof useFriends>;

type Editing = "new" | "edit" | "add";

/** Foto, nombre, descripción y gente: el mismo sitio para crear, editar y añadir (`GroupEditor` en la app). */
function GroupEditor({ mode, group, social, userId, onSaved }: { mode: Editing; group: FriendGroup | null; social: Social; userId: string; onSaved: () => Promise<void> }) {
  const [name, setName] = useState(group?.name ?? "");
  const [description, setDescription] = useState(group?.description ?? "");
  const [photo, setPhoto] = useState<string | null>(group?.photo_url ?? null);
  const [picked, setPicked] = useState<string[]>([]);
  const [uploading, setUploading] = useState(false);
  const [busy, setBusy] = useState(false);
  const fileRef = useRef<HTMLInputElement>(null);
  const inside = group ? [...group.people.map((p) => p.user_id), ...group.waiting] : [];
  const rows = mode === "edit" ? [] : social.friends.filter((f) => !inside.includes(f.friend_id));
  const ready = mode === "add" ? picked.length > 0 : name.trim().length > 0 && (mode === "edit" || picked.length > 0);
  const pickPhoto = async (file: File | undefined) => {
    if (!file) return;
    setUploading(true);
    const url = await uploadRoutineCover(userId, file, "group");
    setUploading(false);
    if (url) { void hapticNotify("success"); setPhoto(url); } else { void hapticNotify("error"); toast.error("No se pudo subir la foto. Inténtalo de nuevo."); }
  };
  const save = async () => {
    if (busy || uploading || !ready) return;
    setBusy(true);
    const answer = mode === "add" && group ? (await inviteToGroup(group.id, picked) ? "ok" : "error") : await saveGroup(group, { name: name.trim(), description: description.trim(), photo }, picked);
    if (answer === "ok") { void hapticNotify("success"); await onSaved(); return; }
    setBusy(false);
    void hapticNotify("error");
    toast.error(answer === "limit" ? GROUP_COPY.limit : GROUP_COPY.failed);
  };
  return (
    <form className="flex min-h-0 flex-1 flex-col gap-4 pb-6" onSubmit={(event) => { event.preventDefault(); void save(); }}>
      <div className="flex min-h-0 flex-col gap-4 overflow-y-auto">
        {mode !== "add" && (
          <>
            <div className="flex flex-col items-center gap-1">
              <button type="button" disabled={uploading} aria-label={photo ? GROUP_COPY.change : GROUP_COPY.photo} onClick={() => { void hapticSelection(); fileRef.current?.click(); }} className="flex flex-col items-center gap-2 active:opacity-60">
                <FriendFace name={name.trim() || "G"} url={photo} size={84} />
                <span className="type-subhead font-semibold">{uploading ? "Subiendo…" : photo ? GROUP_COPY.change : GROUP_COPY.photo}</span>
              </button>
              {photo && !uploading && <button type="button" onClick={() => { void hapticSelection(); setPhoto(null); }} className="min-h-11 px-3 type-subhead text-muted-foreground active:opacity-60">{GROUP_COPY.noPhoto}</button>}
              <input ref={fileRef} type="file" accept="image/*" aria-label="Foto del grupo" className="hidden" onChange={(event) => { void pickPhoto(event.target.files?.[0]); event.target.value = ""; }} />
            </div>
            <label className="block"><span className="mb-2 block type-footnote text-muted-foreground">{GROUP_COPY.name}</span>
              <input value={name} maxLength={30} onChange={(event) => setName(event.target.value)} placeholder={GROUP_COPY.placeholder} autoComplete="off" className="h-12 w-full rounded-[14px] bg-secondary px-4 type-body placeholder:text-muted-foreground" />
            </label>
            <label className="block"><span className="mb-2 block type-footnote text-muted-foreground">{GROUP_COPY.description}</span>
              <textarea value={description} maxLength={200} rows={2} onChange={(event) => setDescription(event.target.value)} placeholder={GROUP_COPY.descriptionHint} className="block w-full resize-none rounded-[14px] bg-secondary px-4 py-3 type-body placeholder:text-muted-foreground" />
            </label>
          </>
        )}
        {mode === "add" && !rows.length && <p className="type-subhead text-muted-foreground">{GROUP_COPY.everyone}</p>}
        {rows.length > 0 && (
          <ul className="surface-card shrink-0 px-4">
            {rows.map((row, i) => {
              const id = row.friend_id, on = picked.includes(id);
              return (
                <li key={id} className={cn(i > 0 && "sep-t")}>
                  <button type="button" role="checkbox" aria-checked={on} onClick={() => { void hapticSelection(); setPicked(on ? picked.filter((item) => item !== id) : [...picked, id]); }}
                    className="flex min-h-[60px] w-full items-center gap-3 text-left active:opacity-60">
                    <FriendFace name={row.name} url={social.faces.find((face) => face.friend_id === id)?.avatar_url} />
                    <span className="min-w-0 flex-1 truncate type-body font-semibold">{row.name}</span>
                    <span aria-hidden="true" className={cn("flex h-7 w-7 items-center justify-center rounded-[9px]", on ? "bg-[hsl(var(--brand))] text-black" : "bg-foreground/10")}>{on && <Check className="h-4 w-4" strokeWidth={3} />}</span>
                  </button>
                </li>
              );
            })}
          </ul>
        )}
      </div>
      {(mode !== "add" || rows.length > 0) && <Button type="submit" className="h-12 w-full shrink-0" disabled={busy || uploading || !ready}>{mode === "new" ? "Crear grupo" : mode === "add" ? "Invitar" : "Guardar"}</Button>}
    </form>
  );
}

/** Quién está y quién administra; al tocar a alguien, compararos o añadirlo a amigos y, si administras tú, nombrarlo y sacarlo (`GroupPeopleCard` en la app). */
function GroupPeople({ group, isFriend, asked, onFriend, onAsk, onAdd, onAdmin, onRemove, onReport, onBlock }: { group: FriendGroup; isFriend: (id: string) => boolean; asked: string[]; onFriend: (id: string) => void; onAsk: (id: string) => void; onAdd: () => void; onAdmin: (id: string, admin: boolean) => void; onRemove: (id: string, name: string) => void; onReport: (id: string, name: string) => void; onBlock: (id: string, name: string) => void }) {
  const people = [...group.people].sort((a, b) => Number(b.is_me) - Number(a.is_me) || Number(b.is_admin ?? false) - Number(a.is_admin ?? false) || a.name.localeCompare(b.name));
  const row = "flex min-h-[60px] w-full items-center gap-3 text-left";
  return (
    <section aria-label="Personas" className="surface-card shrink-0 px-4 pb-1 pt-4">
      <h3 className="type-title3">{group.people.length === 1 ? "1 persona" : `${group.people.length} personas`}</h3>
      <ul className="mt-1">
        {people.map((p, i) => {
          const line = (
            <>
              <FriendFace name={p.name.replace("@", "")} url={p.avatar_url} />
              <span className="min-w-0 flex-1 truncate type-body font-semibold">{p.is_me ? "Tú" : p.name}</span>
              {p.is_admin && <span className="type-footnote text-muted-foreground">{GROUP_COPY.admin}</span>}
            </>
          );
          return (
            <li key={p.user_id} className={cn(i > 0 && "sep-t")}>
              {p.is_me ? <span className={row}>{line}</span> : (
                <DropdownMenu>
                  <DropdownMenuTrigger aria-label={`Opciones de ${p.name}`} className={cn(row, "active:opacity-60")}>{line}<MoreHorizontal className="h-5 w-5 shrink-0 text-muted-foreground" aria-hidden="true" /></DropdownMenuTrigger>
                  <DropdownMenuContent align="end">
                    {isFriend(p.user_id) ? <DropdownMenuItem onSelect={() => onFriend(p.user_id)}>{GROUP_COPY.compare}</DropdownMenuItem>
                      : <DropdownMenuItem disabled={asked.includes(p.user_id)} onSelect={() => onAsk(p.user_id)}>{asked.includes(p.user_id) ? GROUP_COPY.asked : GROUP_COPY.add}</DropdownMenuItem>}
                    {group.mine && !p.is_creator && <DropdownMenuItem onSelect={() => onAdmin(p.user_id, !p.is_admin)}>{p.is_admin ? GROUP_COPY.dropAdmin : GROUP_COPY.makeAdmin}</DropdownMenuItem>}
                    {group.mine && !p.is_creator && <DropdownMenuItem className="text-destructive focus:text-destructive" onSelect={() => onRemove(p.user_id, p.name)}>{GROUP_COPY.remove}</DropdownMenuItem>}
                    <DropdownMenuItem onSelect={() => onReport(p.user_id, p.name)}>{SAFETY_COPY.report}</DropdownMenuItem>
                    <DropdownMenuItem className="text-destructive focus:text-destructive" onSelect={() => onBlock(p.user_id, p.name)}>{SAFETY_COPY.block}</DropdownMenuItem>
                  </DropdownMenuContent>
                </DropdownMenu>
              )}
            </li>
          );
        })}
        {(group.pending ?? []).map((p) => (
          <li key={p.user_id} className="sep-t flex min-h-[60px] items-center gap-3">
            <span className="opacity-50"><FriendFace name={p.name.replace("@", "")} url={p.avatar_url} /></span>
            <span className="min-w-0 flex-1"><span className="block truncate type-body text-muted-foreground">{p.name}</span><span className="block type-footnote text-muted-foreground">Sin responder</span></span>
            {group.mine && <button type="button" aria-label={`Quitar la invitación de ${p.name}`} onClick={() => onRemove(p.user_id, p.name)} className="flex h-11 w-11 items-center justify-center text-muted-foreground active:opacity-60"><X className="h-4 w-4" strokeWidth={2.5} aria-hidden="true" /></button>}
          </li>
        ))}
      </ul>
      {group.mine && (
        <button type="button" onClick={onAdd} className="sep-t flex min-h-[52px] w-full items-center gap-3 text-left active:opacity-60">
          <span className="flex-1 type-body">{GROUP_COPY.invite}</span><Plus className="h-5 w-5" strokeWidth={2} aria-hidden="true" />
        </button>
      )}
    </section>
  );
}

/** El ranking y los músculos del grupo; sin Plus, qué añade (`GroupScreen` en la app). */
function GroupCompare({ group, isFriend, onFriend }: { group: FriendGroup; isFriend: (id: string) => boolean; onFriend: (id: string) => void }) {
  const [board, setBoard] = useState<RankBoard | null>(null);
  useEffect(() => { let active = true; void loadBoard(group.id).then((next) => { if (active && next) setBoard(next); }); return () => { active = false; }; }, [group.id, group.people.length]);
  if (board?.plus === false) return <SocialPlusCard where="group" />;
  return (
    <>
      {board && board.rows.length > 1 && <RankingCard board={board} faces={group.people.map((p) => ({ friend_id: p.user_id, name: p.name, avatar_url: p.avatar_url }))} opens={isFriend} onOpen={onFriend} />}
      <GroupMuscles group={group} />
    </>
  );
}

/** Tus grupos en Amigos: invitaciones, cómo vas en cada uno y crear otro (`FriendGroupsSection` en la app). */
export default function FriendGroups({ social, userId, onOpenFriend, direct }: { social: Social; userId: string; onOpenFriend: (id: string) => void;
  /** Abierto desde arriba: solo la hoja de este grupo, sin la lista. `onAll` lleva a Amigos. */
  direct?: { group: FriendGroup; onClose: () => void; onAll: () => void } }) {
  const [groups, setGroups] = useState<FriendGroup[] | null>(knownGroups);
  const [openId, setOpenId] = useState<string | null>(direct?.group.id ?? null);
  const [editing, setEditing] = useState<Editing | null>(null);
  /** A quién le acabas de pedir amistad. */
  const [asked, setAsked] = useState<string[]>([]);
  const [reporting, setReporting] = useState<ReportTarget | null>(null);
  /** Lo primero, hablar; «Grupo» tiene el ranking, la gente y lo demás. Sin nadie más dentro, al revés. */
  const [tab, setTab] = useState<"chat" | "info">(direct && direct.group.people.length < 2 ? "info" : "chat");
  const chats = useGroupChats();
  const openGroup = useCallback((group: FriendGroup) => { setTab(group.people.length > 1 ? "chat" : "info"); setOpenId(group.id); }, []);
  const load = useCallback(async () => { const next = await loadGroups(); if (next) setGroups(next); return next; }, []);
  useEffect(() => {
    void refreshGroupChats();
    void load();
  }, [load]);
  const closed = openId === null && editing === null, onClose = direct?.onClose;
  // Se desmonta cuando la hoja ya se ha ido.
  useEffect(() => { if (!closed || !onClose) return; const timer = window.setTimeout(onClose, 400); return () => window.clearTimeout(timer); }, [closed, onClose]);
  // Al cerrar, la hoja conserva lo que enseñaba mientras se va.
  const last = useRef<FriendGroup | null>(null);
  const open = groups?.find((g) => g.id === openId) ?? null;
  if (open) last.current = open;
  const shown = open ?? last.current;
  const chatOf = (id: string) => chats?.find((c) => c.group_id === id);
  if (!groups) return null;

  const invites = groups.filter((g) => !g.joined), mine = groups.filter((g) => g.joined);
  if (!direct && !invites.length && !mine.length && !social.friends.length) return null;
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
  // Se ve al momento; si el servidor dice que no, vuelve.
  const change = async (group: FriendGroup, next: FriendGroup, job: Promise<boolean>) => {
    setGroups(groups.map((g) => (g.id === group.id ? next : g)));
    if (await job) void hapticNotify("success"); else { void hapticNotify("error"); toast.error(GROUP_COPY.failed); }
    void load();
  };
  const admin = (group: FriendGroup, id: string, on: boolean) =>
    void change(group, { ...group, people: group.people.map((p) => (p.user_id === id ? { ...p, is_admin: on } : p)) }, setAdmin(group.id, id, on));
  const mute = async (group: FriendGroup, on: boolean) => {
    void hapticTap();
    if (await muteGroup(group.id, on)) { void hapticNotify("success"); toast.success(on ? "No te avisaremos de este grupo." : "Te avisaremos de lo que se diga."); } else { void hapticNotify("error"); toast.error(GROUP_COPY.failed); }
    void refreshGroupChats();
  };
  const ask = async (group: FriendGroup, id: string) => {
    void hapticTap();
    setAsked((list) => [...list, id]);
    const answer = await askGroupFriend(group.id, id), good = answer === "sent" || answer === "added" || answer === "friends";
    void hapticNotify(good ? "success" : "error");
    if (good) toast.success(ADD_ANSWERS[answer]); else { setAsked((list) => list.filter((item) => item !== id)); toast.error(ADD_ANSWERS[answer]); }
    if (answer === "added" || answer === "friends") void social.load();
  };
  // Ya no os veis: ni aquí ni entre tus amigos.
  const gone = () => { void load(); void social.load(); };
  const block = async (id: string, name: string) => { if (await askToBlock(id, name)) gone(); };
  const remove = (group: FriendGroup, id: string, name: string) => {
    if (!window.confirm(`¿Sacar a ${name} de «${group.name}»?`)) return;
    void change(group, { ...group, people: group.people.filter((p) => p.user_id !== id), waiting: group.waiting.filter((item) => item !== id), pending: group.pending?.filter((p) => p.user_id !== id) }, leaveGroup(group.id, id));
  };
  return (
    <>
      {!direct && invites.map((group) => (
        <section key={group.id} aria-label={`Invitación a ${group.name}`} className="surface-card p-4">
          <span className="flex items-center gap-3">
            <FriendFace name={group.name} url={group.photo_url} size={48} />
            <span className="min-w-0 flex-1"><h3 className="truncate type-title3">{group.name}</h3><p className="type-subhead text-muted-foreground">{groupInvite(group)}</p></span>
          </span>
          {group.description && <p className="mt-3 type-subhead">{group.description}</p>}
          <p className="mt-3 type-footnote text-muted-foreground">{GROUP_COPY.sees}</p>
          <span className="mt-3 grid grid-cols-2 gap-2">
            <Button type="button" variant="secondary" className="h-11" onClick={() => void answer(group, false)}>Ahora no</Button>
            <Button type="button" className="h-11" onClick={() => void answer(group, true)}>Entrar</Button>
          </span>
        </section>
      ))}
      {!direct && <section aria-label={GROUP_COPY.title} className="surface-card px-4 pb-1 pt-4">
        <h3 className="type-title3">{GROUP_COPY.title}</h3>
        {!mine.length && <p className="mt-1 type-subhead text-muted-foreground">{GROUP_COPY.hint}</p>}
        <ul className="mt-1">
          {mine.map((group) => (
            <li key={group.id} className="sep-b">
              <button type="button" onClick={() => { void hapticSelection(); openGroup(group); }} className="flex min-h-[64px] w-full items-center gap-3 text-left active:opacity-60">
                <FriendFace name={group.name} url={group.photo_url} size={44} />
                <span className="min-w-0 flex-1"><span className="block truncate type-body font-semibold">{group.name}</span><span className="block truncate type-footnote text-muted-foreground">{lastLine(chatOf(group.id)) || groupPlace(group, social.board?.plus !== false)}</span></span>
                {(chatOf(group.id)?.unread ?? 0) > 0 && <span aria-label={`${chatOf(group.id)?.unread} sin leer`} className="flex h-6 min-w-6 shrink-0 items-center justify-center rounded-full bg-[hsl(var(--brand))] px-1.5 type-footnote font-semibold tabular-nums text-black">{chatOf(group.id)?.unread}</span>}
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
      </section>}
      <ResponsiveSheet bar action={direct && { label: "Amigos", onClick: () => { void hapticSelection(); setOpenId(null); direct.onAll(); } }} open={!!open && editing === null} onOpenChange={(on) => { if (!on) setOpenId(null); }} title={shown?.name ?? ""}>
        {shown && chats && (
          <Tabs value={tab} onValueChange={(next) => { void hapticSelection(); setTab(next as "chat" | "info"); }} className="mb-3 shrink-0">
            <TabsList aria-label="Ver" className="flex w-full"><TabsTrigger value="chat">{CHAT_COPY.tab}</TabsTrigger><TabsTrigger value="info">{CHAT_COPY.info}</TabsTrigger></TabsList>
          </Tabs>
        )}
        {shown && chats && tab === "chat" && open && <GroupChat key={shown.id} group={shown} userId={userId} onReport={setReporting} />}
        {shown && (!chats || tab === "info") && (
          <div className="flex min-h-0 flex-col gap-4 overflow-y-auto pb-6">
            <div className="flex shrink-0 flex-col items-center gap-2 text-center">
              <FriendFace name={shown.name} url={shown.photo_url} size={84} />
              {shown.description && <p className="max-w-[320px] whitespace-pre-line type-subhead">{shown.description}</p>}
              {shown.mine && <button type="button" onClick={() => { void hapticTap(); setEditing("edit"); }} className="min-h-11 px-3 type-subhead font-semibold active:opacity-60">{GROUP_COPY.edit}</button>}
            </div>
            {shown.people.length > 1
              ? <GroupCompare key={shown.id} group={shown} isFriend={(id) => social.friends.some((f) => f.friend_id === id)} onFriend={(id) => { setOpenId(null); onOpenFriend(id); }} />
              : <p className="type-subhead text-muted-foreground">{groupPlace(shown)}. Empieza cuando entre alguien más.</p>}
            <GroupPeople group={shown} isFriend={(id) => social.friends.some((f) => f.friend_id === id)} asked={asked} onFriend={(id) => { setOpenId(null); onOpenFriend(id); }} onAsk={(id) => void ask(shown, id)} onAdd={() => { void hapticTap(); setEditing("add"); }} onAdmin={(id, on) => admin(shown, id, on)} onRemove={(id, name) => remove(shown, id, name)}
              onReport={(id, name) => setReporting({ name, user: id, group: shown.id })} onBlock={(id, name) => void block(id, name)} />
            <div className="shrink-0">
              {chats && <Button type="button" variant="ghost" size="lg" className="w-full" onClick={() => void mute(shown, !chatOf(shown.id)?.muted)}>{chatOf(shown.id)?.muted ? CHAT_COPY.unmute : CHAT_COPY.mute}</Button>}
              <Button type="button" variant="ghost" size="lg" className="w-full" onClick={() => setReporting({ name: `«${shown.name}»`, group: shown.id })}>{SAFETY_COPY.reportGroup}</Button>
              <Button type="button" variant="ghost" size="lg" className="w-full text-destructive" onClick={() => void leave(shown)}>{GROUP_COPY.leave}</Button>
            </div>
          </div>
        )}
      </ResponsiveSheet>
      <ReportSheet target={reporting} onClose={() => setReporting(null)} onBlocked={gone} />
      <ResponsiveSheet open={editing !== null} onOpenChange={(on) => { if (!on) setEditing(null); }} title={editing === "new" ? "Grupo nuevo" : editing === "add" ? GROUP_COPY.invite : GROUP_COPY.edit}>
        {editing && <GroupEditor mode={editing} group={editing === "new" ? null : shown} userId={userId} social={social} onSaved={async () => { await load(); setEditing(null); }} />}
      </ResponsiveSheet>
    </>
  );
}
