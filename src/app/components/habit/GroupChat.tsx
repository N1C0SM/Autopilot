import { Fragment, useCallback, useEffect, useLayoutEffect, useRef, useState } from "react";
import { ArrowUp, Check, Dumbbell } from "lucide-react";
import { toast } from "sonner";
import { FriendFace } from "@/app/components/habit/Friends";
import type { ReportTarget } from "@/app/components/habit/ReportSheet";
import { Button } from "@/shared/components/ui/button";
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuTrigger } from "@/shared/components/ui/dropdown-menu";
import { Spinner } from "@/shared/components/ui/spinner";
import type { FriendGroup } from "@/shared/lib/friendGroups";
import { CHAT_COPY, chatDay, chatTime, cheerWorkout, deleteMessage, loadThread, markChatRead, mergeChat, QUICK_REPLIES, refreshGroupChats, sendMessage, workoutLine, type GroupMessage } from "@/shared/lib/groupChat";
import { hapticNotify, hapticSelection, hapticTap } from "@/shared/lib/native";
import { SAFETY_COPY } from "@/shared/lib/safety";
import { cn } from "@/shared/lib/utils";

/** El chat del grupo (`GroupChatView` en la app): mensajes, quién ha entrenado y respuestas de un toque. Con él abierto, lo nuevo entra solo. */
export default function GroupChat({ group, onReport }: { group: FriendGroup; onReport: (target: ReportTarget) => void }) {
  const [messages, setMessages] = useState<GroupMessage[] | null>(null);
  const [more, setMore] = useState(false);
  const [failed, setFailed] = useState(false);
  const [gone, setGone] = useState(false);
  const [text, setText] = useState("");
  const list = useRef<HTMLDivElement>(null);
  /** Pegado al final, salvo que estés leyendo lo de arriba. */
  const stuck = useRef(true);
  /** Lo que se cargó de arriba no mueve lo que estás leyendo. */
  const keep = useRef<number | null>(null);

  const load = useCallback(async () => {
    const next = await loadThread(group.id);
    if (next === undefined) { setFailed(true); return; }
    setFailed(false);
    if (next === null) { setGone(true); return; }
    // Sin novedades no se repinta nada.
    setMessages((old) => { const merged = mergeChat(old ?? [], next.messages); return old && JSON.stringify(old) === JSON.stringify(merged) ? old : merged; });
    setMore((was) => was || next.more);
    markChatRead(group.id);
  }, [group.id]);
  useEffect(() => {
    void load();
    const timer = window.setInterval(() => { if (document.visibilityState === "visible") void load(); }, 3000);
    return () => { window.clearInterval(timer); void refreshGroupChats(); };
  }, [load]);
  useLayoutEffect(() => {
    const box = list.current;
    if (!box) return;
    if (keep.current !== null) { box.scrollTop += box.scrollHeight - keep.current; keep.current = null; }
    else if (stuck.current) box.scrollTop = box.scrollHeight;
  }, [messages]);

  const older = async () => {
    const first = messages?.find((m) => !m.state);
    if (!first) return;
    void hapticTap();
    const next = await loadThread(group.id, first.at);
    if (!next) { toast.error("No se pudo cargar. Inténtalo de nuevo."); return; }
    keep.current = list.current?.scrollHeight ?? null;
    setMore(next.more);
    setMessages((old) => [...next.messages, ...(old ?? [])]);
  };
  const deliver = async (message: GroupMessage) => {
    const answer = await sendMessage(group.id, message.id, message.body);
    if (answer === "sent") { void load(); return; }
    void hapticNotify("error");
    setMessages((old) => (old ?? []).map((m) => (m.id === message.id ? { ...m, state: "failed" } : m)));
    if (answer === "missing") setGone(true); else toast.error(answer === "limit" ? CHAT_COPY.limit : CHAT_COPY.failed);
  };
  const say = (words: string) => {
    const body = words.trim();
    if (!body) return;
    void hapticTap();
    stuck.current = true;
    const message: GroupMessage = { id: crypto.randomUUID(), user_id: "", name: "Tú", kind: "text", body, at: new Date().toISOString(), is_me: true, cheers: 0, cheered: false, state: "sending" };
    setMessages((old) => [...(old ?? []), message]);
    void deliver(message);
  };
  const retry = (message: GroupMessage) => {
    void hapticTap();
    setMessages((old) => (old ?? []).map((m) => (m.id === message.id ? { ...m, state: "sending" } : m)));
    void deliver(message);
  };
  const remove = async (message: GroupMessage) => {
    void hapticSelection();
    setMessages((old) => (old ?? []).filter((m) => m.id !== message.id));
    if (!message.state && !(await deleteMessage(message.id))) { void hapticNotify("error"); toast.error("No se pudo borrar. Inténtalo de nuevo."); void load(); }
  };
  const cheer = async (message: GroupMessage) => {
    const on = !message.cheered;
    void hapticTap();
    setMessages((old) => (old ?? []).map((m) => (m.id === message.id ? { ...m, cheered: on, cheers: Math.max(0, m.cheers + (on ? 1 : -1)) } : m)));
    if (!(await cheerWorkout(message.id, on))) { void hapticNotify("error"); void load(); }
  };
  const copy = (message: GroupMessage) => { void navigator.clipboard?.writeText(message.body).then(() => hapticSelection(), () => undefined); };
  const face = (message: GroupMessage) => group.people.find((p) => p.user_id === message.user_id)?.avatar_url;

  const options = (message: GroupMessage) => (
    <DropdownMenuContent align={message.is_me ? "end" : "start"}>
      {message.kind === "text" && <DropdownMenuItem onSelect={() => copy(message)}>{CHAT_COPY.copy}</DropdownMenuItem>}
      {!message.is_me && <DropdownMenuItem onSelect={() => onReport({ name: message.name, user: message.user_id, group: group.id, chat: message.id })}>{SAFETY_COPY.report}</DropdownMenuItem>}
      {(message.is_me || group.mine) && <DropdownMenuItem className="text-destructive focus:text-destructive" onSelect={() => void remove(message)}>{CHAT_COPY.remove}</DropdownMenuItem>}
    </DropdownMenuContent>
  );

  if (gone) return <p className="py-10 text-center type-subhead text-muted-foreground">{CHAT_COPY.gone}</p>;
  return (
    <div className="flex min-h-0 flex-1 flex-col">
      <div ref={list} role="log" aria-live="polite" aria-label={`Chat de ${group.name}`} onScroll={(event) => { const box = event.currentTarget; stuck.current = box.scrollHeight - box.scrollTop - box.clientHeight < 80; }}
        className="flex min-h-[240px] flex-1 flex-col overflow-y-auto pb-3 lg:h-[52dvh] lg:flex-none">
        {messages === null && (failed
          ? <div className="m-auto text-center"><p className="type-subhead text-muted-foreground">No se ha podido cargar el chat.</p><Button variant="secondary" className="mt-3 h-11" onClick={() => void load()}>Reintentar</Button></div>
          : <span className="m-auto"><Spinner /></span>)}
        {messages?.length === 0 && <p className="m-auto type-subhead text-muted-foreground">{CHAT_COPY.empty}</p>}
        {more && messages && messages.length > 0 && <button type="button" onClick={() => void older()} className="min-h-11 shrink-0 self-center px-4 type-subhead font-semibold active:opacity-60">{CHAT_COPY.older}</button>}
        {/* Pocos mensajes: abajo, junto a donde se escribe. */}
        {!!messages?.length && <span className="mt-auto" />}
        {messages?.map((message, i) => {
          const before = messages[i - 1], day = chatDay(message.at), newDay = !before || chatDay(before.at) !== day;
          const first = newDay || before.user_id !== message.user_id || before.is_me !== message.is_me || before.kind !== message.kind;
          const last = messages[i + 1], ends = !last || last.user_id !== message.user_id || last.is_me !== message.is_me || last.kind !== message.kind || chatDay(last.at) !== day;
          return (
            <Fragment key={message.id}>
              {newDay && <p className="shrink-0 py-3 text-center type-footnote text-muted-foreground">{day}</p>}
              {message.kind === "workout" ? (
                <div className="my-2 flex shrink-0 items-center gap-3 rounded-[16px] bg-card p-3">
                  <FriendFace name={message.name.replace("@", "")} url={face(message)} size={36} />
                  <DropdownMenu>
                    <DropdownMenuTrigger aria-label={`Opciones: ${workoutLine(message)}`} className="min-w-0 flex-1 text-left active:opacity-60">
                      <span className="block type-subhead font-semibold">{workoutLine(message)}</span>
                      <span className="block type-footnote text-muted-foreground">{chatTime(message.at)}{message.is_me && message.cheers > 0 ? ` · ${message.cheers === 1 ? "1 te anima" : `${message.cheers} te animan`}` : ""}</span>
                    </DropdownMenuTrigger>
                    {options(message)}
                  </DropdownMenu>
                  {!message.is_me && (
                    <button type="button" aria-pressed={message.cheered} onClick={() => void cheer(message)}
                      className={cn("flex h-11 shrink-0 items-center gap-1.5 rounded-[12px] px-3.5 type-subhead font-semibold transition-colors active:opacity-60", message.cheered ? "bg-[hsl(var(--done-row))]" : "bg-foreground/10")}>
                      {message.cheered ? <Check className="h-4 w-4 text-[hsl(var(--brand))]" strokeWidth={3} aria-hidden="true" /> : <Dumbbell className="h-4 w-4" strokeWidth={2} aria-hidden="true" />}
                      {message.cheered ? CHAT_COPY.cheered : CHAT_COPY.cheer}{message.cheers > 0 && <span className="tabular-nums">{message.cheers}</span>}
                    </button>
                  )}
                </div>
              ) : (
                <div className={cn("shrink-0", first ? "mt-2.5" : "mt-1")}>
                <div className={cn("flex items-end gap-2", message.is_me && "justify-end")}>
                  {!message.is_me && <span className="w-7 shrink-0">{ends && <FriendFace name={message.name.replace("@", "")} url={face(message)} size={28} />}</span>}
                  <div className={cn("flex max-w-[78%] flex-col", message.is_me && "items-end")}>
                    {first && !message.is_me && <span className="mb-1 px-1 type-footnote text-muted-foreground">{message.name}</span>}
                    <DropdownMenu>
                      <DropdownMenuTrigger disabled={message.state === "sending"} aria-label={`${message.is_me ? "Tú" : message.name}: ${message.body}. Opciones`}
                        className={cn("whitespace-pre-wrap break-words rounded-[18px] px-3.5 py-2 text-left type-body [overflow-wrap:anywhere] active:opacity-70", message.is_me ? "bg-foreground text-background" : "bg-secondary", message.state === "sending" && "opacity-60")}>{message.body}</DropdownMenuTrigger>
                      {options(message)}
                    </DropdownMenu>
                  </div>
                </div>
                {/* Debajo, para que la cara quede a la altura del mensaje. */}
                <div className={cn("flex", message.is_me ? "justify-end" : "pl-9")}>
                    {message.state === "failed" ? <button type="button" onClick={() => retry(message)} className="min-h-11 px-1 type-footnote font-semibold text-destructive active:opacity-60">{CHAT_COPY.retry}</button>
                      : ends && <span className="mt-1 px-1 type-footnote text-muted-foreground">{message.state === "sending" ? "Enviando…" : chatTime(message.at)}</span>}
                  </div>
                </div>
              )}
            </Fragment>
          );
        })}
      </div>
      <div className="shrink-0 pt-2" style={{ paddingBottom: "max(env(safe-area-inset-bottom), 12px)" }}>
        {!text && messages !== null && (
          <div className="-mx-5 mb-2 flex gap-2 overflow-x-auto px-5 no-scrollbar" role="group" aria-label="Respuestas rápidas">
            {QUICK_REPLIES.map((reply) => <button key={reply} type="button" onClick={() => say(reply)} className="h-11 shrink-0 whitespace-nowrap rounded-[14px] bg-secondary px-4 type-subhead font-semibold active:opacity-60">{reply}</button>)}
          </div>
        )}
        <form className="flex items-end gap-2" onSubmit={(event) => { event.preventDefault(); say(text); setText(""); }}>
          <textarea value={text} rows={1} maxLength={500} aria-label={CHAT_COPY.placeholder} placeholder={CHAT_COPY.placeholder} enterKeyHint="send"
            onChange={(event) => { setText(event.target.value); event.target.style.height = "auto"; event.target.style.height = `${Math.min(event.target.scrollHeight, 120)}px`; }}
            ref={(box) => { if (box && !text) box.style.height = ""; }}
            onKeyDown={(event) => { if (event.key === "Enter" && !event.shiftKey && !event.nativeEvent.isComposing) { event.preventDefault(); say(text); setText(""); } }}
            className="block h-12 min-w-0 flex-1 resize-none rounded-[14px] bg-secondary px-4 py-3 text-[17px] leading-6 outline-none placeholder:text-muted-foreground focus-visible:ring-1 focus-visible:ring-foreground/25" />
          <Button type="submit" size="icon" variant="hero" aria-label="Enviar" disabled={!text.trim()} className="h-12 w-12 shrink-0 !rounded-[14px]"><ArrowUp className="h-5 w-5" /></Button>
        </form>
      </div>
    </div>
  );
}
