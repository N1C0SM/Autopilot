import { useCallback, useEffect, useState } from "react";
import { Share, ChevronRight } from "lucide-react";
import { toast } from "sonner";
import { Button } from "@/shared/components/ui/button";
import { supabase } from "@/shared/integrations/supabase/client";
import { ADD_ANSWERS, addFriend, answerRequest, cleanUsername, friendInvite, linkCode, NAME_ANSWERS, saveUsername, type FriendRequest } from "@/shared/lib/friendInvites";
import { avatarSrc } from "@/shared/lib/avatarChoices";
import { addDays, toYmd } from "@/shared/lib/habit";
import { muscleRanks } from "@/shared/lib/muscleRanks";
import { buildExerciseHistory, type WorkoutLogRecord } from "@/shared/lib/workoutMetrics";
import { cn } from "@/shared/lib/utils";
import { hapticNotify, hapticSelection, hapticTap } from "@/shared/lib/native";
import { rankingLine, rankOf, weekLeft, type Ranked } from "@/shared/lib/friendRanking";

/** El nombre completo y la cara de cada amigo, y lo tuyo (`get_friend_faces`); `visible`, si los demás ven lo tuyo. */
export interface Face { friend_id: string; name: string | null; avatar_url: string | null; is_me: boolean; visible: boolean }

/** Foto redonda de un amigo; sin foto visible, su inicial (`FriendFace` en la app). */
export function FriendFace({ name, url, size = 36, ring }: { name: string; url?: string | null; size?: number; ring?: string }) {
  const [failed, setFailed] = useState<string | null>(null);
  return (
    <span aria-hidden="true" className="flex shrink-0 items-center justify-center overflow-hidden rounded-full bg-foreground/10 font-bold text-foreground"
      style={{ width: size, height: size, fontSize: size * 0.4, ...(ring ? { border: `3px solid ${ring}` } : {}) }}>
      {url && failed !== url ? <img src={avatarSrc(url)} alt="" decoding="async" onError={() => setFailed(url)} className="h-full w-full object-cover" /> : name.slice(0, 1).toUpperCase()}
    </span>
  );
}

interface Friend { friend_id: string; name: string; trained_this_week: boolean; shared_weeks: number }

/** Las funciones llegan con `20261228170000_friends.sql`; los tipos generados aún no las conocen. */
const rpc = supabase.rpc.bind(supabase) as unknown as
  (fn: string, args?: Record<string, unknown>) => PromiseLike<{ data: unknown; error: unknown }>;

/** Comparte tu enlace para invitar; sin menú de compartir, lo copia. */
export async function shareInvite({ code, username }: { code: string | null; username: string | null }) {
  if (!code || !username) return;
  const text = friendInvite(code, username);
  try {
    if (navigator.share) await navigator.share({ text });
    else { await navigator.clipboard.writeText(text); toast.success("Invitación copiada"); }
  } catch (error) {
    if (!(error instanceof DOMException && error.name === "AbortError")) toast.error("No se pudo compartir.");
  }
}
/** Publica tu nivel por músculo para tus amigos; sin la función en el servidor, nada. */
export const publishRanks = (levels: Record<string, number>) => { void Promise.resolve(rpc("set_my_muscle_levels", { p_levels: levels })).catch(() => undefined); };
/** Tu nivel por músculo, de tus series guardadas; vacío sin entrenos o sin red. */
export async function myRanks(userId: string): Promise<Record<string, number>> {
  const { data, error } = await supabase.from("workout_logs").select("exercise_name, logged_at, sets_completed")
    .eq("user_id", userId).gte("logged_at", toYmd(addDays(-370, new Date()))).order("logged_at", { ascending: false }).limit(1000);
  return error || !data?.length ? {} : muscleRanks(buildExerciseHistory(data as WorkoutLogRecord[]));
}
/** Tu nivel por músculo, al día para tus amigos sin tener que abrir Progreso: al entrar y tras cada entreno (`MuscleRank.sync` en la app). */
export async function syncMuscleRanks(userId: string, stamp: string) {
  const key = `autopilot:ranks-synced:${userId}`;
  const value = `${toYmd(new Date())}|${stamp}`;
  try { if (localStorage.getItem(key) === value) return; } catch { /* bloqueado */ }
  const ranks = await myRanks(userId);
  if (!Object.keys(ranks).length) return;
  publishRanks(ranks);
  try { localStorage.setItem(key, value); } catch { /* sin espacio */ }
}
/** El nivel por músculo de un amigo; vacío si aún no lo tiene. */
export async function friendRanks(friend: string): Promise<Record<string, number>> {
  const { data, error } = await rpc("get_friend_muscle_levels", { p_friend: friend });
  return !error && data && typeof data === "object" ? data as Record<string, number> : {};
}

/** Pedirle a alguien, por su nombre de usuario, entrenar juntos (`AddFriendField` en la app). Vale pegar la invitación. */
function AddFriendField({ onAdded }: { onAdded: () => void }) {
  const [input, setInput] = useState("");
  const [busy, setBusy] = useState(false);
  const [note, setNote] = useState<string | null>(null);
  const ready = Boolean(linkCode(input)) || cleanUsername(input).length >= 3;
  const add = async () => {
    if (!ready || busy) return;
    setBusy(true);
    const answer = await addFriend(input);
    setBusy(false);
    const good = answer === "sent" || answer === "added";
    void hapticNotify(good ? "success" : "error");
    setNote(ADD_ANSWERS[answer]);
    if (good) setInput("");
    if (answer === "added") onAdded();
  };
  return (
    <form onSubmit={(event) => { event.preventDefault(); void add(); }}>
      <label htmlFor="friend-username" className="sr-only">Nombre de usuario de tu amigo</label>
      <span className="flex gap-2">
        <input id="friend-username" value={input} onChange={(event) => { setInput(event.target.value); setNote(null); }} placeholder="@ su nombre de usuario"
          autoCapitalize="none" autoComplete="off" autoCorrect="off" spellCheck={false} className="h-12 min-w-0 flex-1 rounded-[14px] bg-secondary px-4 type-body placeholder:text-muted-foreground" />
        <Button type="submit" className="h-12 px-5" disabled={busy || !ready}>Añadir</Button>
      </span>
      {note && <p role="status" className="mt-2 type-footnote text-muted-foreground animate-in fade-in">{note}</p>}
    </form>
  );
}

/** «Tu usuario», que se cambia ahí mismo (`UsernameRow` en la app). */
function UsernameRow({ username, onSaved }: { username: string; onSaved: (name: string) => void }) {
  const [draft, setDraft] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [note, setNote] = useState<string | null>(null);
  const save = async () => {
    if (draft === null || busy) return;
    if (draft === username) { setDraft(null); return; }
    setBusy(true);
    const answer = await saveUsername(draft);
    setBusy(false);
    void hapticNotify(answer === "ok" ? "success" : "error");
    if (answer !== "ok") { setNote(NAME_ANSWERS[answer]); return; }
    onSaved(draft); setDraft(null); setNote(null);
  };
  if (draft === null) return (
    <button type="button" onClick={() => { void hapticTap(); setDraft(username); }} aria-label={`Tu usuario, ${username}. Cambiarlo`} className="flex min-h-[52px] w-full items-center gap-3 text-left transition-opacity active:opacity-60">
      <span className="type-body text-muted-foreground">Tu usuario</span>
      <span className="min-w-0 flex-1 truncate text-right type-headline">@{username}</span>
      <span aria-hidden="true" className="type-subhead font-semibold text-muted-foreground">Cambiar</span>
    </button>
  );
  return (
    <form className="py-3" onSubmit={(event) => { event.preventDefault(); void save(); }}>
      <label htmlFor="own-username" className="sr-only">Tu nombre de usuario</label>
      <span className="flex gap-2">
        <span className="flex h-12 min-w-0 flex-1 items-center rounded-[14px] bg-secondary px-4 type-body focus-within:ring-2 focus-within:ring-ring">
          <span aria-hidden="true" className="text-muted-foreground">@</span>
          <input id="own-username" autoFocus value={draft} onChange={(event) => { setDraft(cleanUsername(event.target.value)); setNote(null); }} autoCapitalize="none" autoComplete="off" autoCorrect="off" spellCheck={false}
            className="min-w-0 flex-1 bg-transparent outline-none" />
        </span>
        <Button type="submit" className="h-12 px-5" disabled={busy || draft.length < 3}>Guardar</Button>
      </span>
      <p role="status" className="mt-2 type-footnote text-muted-foreground">{note ?? "Con este nombre te encuentran tus amigos."}</p>
    </form>
  );
}

/** Tus amigos en tu perfil: la lista (y quién te lo ha pedido) y tu nombre de usuario (`FriendsCard` en la app). */
export function FriendsCard({ social, onOpen }: { social: ReturnType<typeof useFriends>; onOpen: () => void }) {
  if (!social.username) return null;
  return (
    <section aria-label="Amigos" className="surface-card px-4">
      <button type="button" onClick={onOpen} className="flex min-h-[52px] w-full items-center gap-2 text-left active:opacity-60">
        <span className="flex-1 type-headline">Amigos</span>
        {social.requests.length > 0
          ? <span className="rounded-full bg-[hsl(var(--brand))] px-2.5 py-0.5 type-footnote font-semibold text-black">{social.requests.length === 1 ? "1 solicitud" : `${social.requests.length} solicitudes`}</span>
          : social.friends.length > 0 && <span className="type-body tabular-nums text-muted-foreground">{social.friends.length}</span>}
        <ChevronRight className="h-4 w-4 text-muted-foreground/70" strokeWidth={2.5} aria-hidden="true" />
      </button>
      <div className="sep-t"><UsernameRow username={social.username} onSaved={social.setUsername} /></div>
    </section>
  );
}

/** Quién quiere entrenar contigo: responde al tocar y, si falla, vuelve (`FriendRequests` en la app). */
export function FriendRequests({ social }: { social: ReturnType<typeof useFriends> }) {
  if (!social.requests.length) return null;
  return (
    <section aria-label="Quieren entrenar contigo" className="surface-card px-4 pb-2 pt-4">
      <h3 className="mb-1 type-title3">{social.requests.length === 1 ? "Quiere entrenar contigo" : "Quieren entrenar contigo"}</h3>
      <ul>
        {social.requests.map((item, i) => (
          <li key={item.user_id} className={cn("py-3", i > 0 && "sep-t")}>
            <span className="flex items-center gap-3">
              <FriendFace name={item.name ?? item.username} url={item.avatar_url} size={40} />
              <span className="min-w-0 flex-1">
                <span className="block truncate type-body font-semibold">{item.name ?? `@${item.username}`}</span>
                {item.name && <span className="block truncate type-footnote text-muted-foreground">@{item.username}</span>}
              </span>
            </span>
            <span className="mt-3 grid grid-cols-2 gap-2">
              <Button type="button" variant="secondary" className="h-11" aria-label={`Ahora no a ${item.username}`} onClick={() => void social.answer(item.user_id, false)}>Ahora no</Button>
              <Button type="button" className="h-11" aria-label={`Aceptar a ${item.username}`} onClick={() => void social.answer(item.user_id, true)}>Aceptar</Button>
            </span>
          </li>
        ))}
      </ul>
    </section>
  );
}

/** «Añadir amigo»: por su nombre o mandándole tu enlace. Igual en Amigos y en Músculos (`AddFriendCard` en la app). */
export function AddFriendCard({ social }: { social: ReturnType<typeof useFriends> }) {
  return (
    <section aria-label="Añadir amigo" className="surface-card flex flex-col gap-3 p-4">
      <h3 className="type-title3">{social.friends.length ? "Añadir amigo" : "Entrena con un amigo"}</h3>
      {social.friends.length === 0 && <p className="type-subhead text-muted-foreground">Escribe su nombre de usuario o mándale tu enlace. Veréis quién entrena más días cada semana.</p>}
      <AddFriendField onAdded={() => void social.load()} />
      <Button type="button" variant="secondary" size="lg" className="w-full" onClick={() => void shareInvite(social)}><Share className="h-4 w-4" aria-hidden="true" /> Mandar mi enlace</Button>
    </section>
  );
}

/** Tus amigos y quién te lo ha pedido; sin las funciones en el servidor, `username` queda en null y no se enseña nada. */
export function useFriends() {
  const [username, setUsername] = useState<string | null>(null);
  /** Lo que lleva dentro el enlace de invitar; no se enseña. */
  const [code, setCode] = useState<string | null>(null);
  const [requests, setRequests] = useState<FriendRequest[]>([]);
  const [friends, setFriends] = useState<Friend[]>([]);
  const [ranking, setRanking] = useState<Ranked[]>([]);
  const [faces, setFaces] = useState<Face[]>([]);
  const [loaded, setLoaded] = useState(false);

  const load = useCallback(async () => {
    const p_today = toYmd(new Date());
    const [own, link, asked, list, week, face] = await Promise.all([rpc("my_username"), rpc("get_friend_code"), rpc("my_friend_requests"),
      rpc("get_friends", { p_today }), rpc("get_friend_ranking", { p_today }), rpc("get_friend_faces")]);
    if (own.error || typeof own.data !== "string") { setLoaded(true); return; }
    setUsername(own.data);
    if (typeof link.data === "string") setCode(link.data);
    if (!asked.error && Array.isArray(asked.data)) setRequests(asked.data as FriendRequest[]);
    const known = !face.error && Array.isArray(face.data) ? face.data as Face[] : [];
    setFaces(known);
    const nameOf = (id: string, name: string) => known.find((item) => item.friend_id === id)?.name ?? name;
    if (!week.error && Array.isArray(week.data)) setRanking((week.data as Ranked[]).map((item) => ({ ...item, name: nameOf(item.user_id, item.name) })));
    if (!list.error && Array.isArray(list.data)) setFriends((list.data as Friend[]).map((item) => ({ ...item, name: nameOf(item.friend_id, item.name) })));
    setLoaded(true);
  }, []);
  useEffect(() => { void load(); }, [load]);

  const answer = async (from: string, accept: boolean) => {
    const before = requests;
    void hapticTap();
    setRequests((items) => items.filter((item) => item.user_id !== from));
    if (await answerRequest(from, accept)) { if (accept) { void hapticNotify("success"); await load(); } return; }
    setRequests(before);
    void hapticNotify("error");
    toast.error("No se pudo responder. Inténtalo de nuevo.");
  };

  return { username, setUsername, code, requests, answer, friends, ranking, faces, loaded, load };
}

/** Un amigo en una lista: su cara, su nombre y se abre (`FriendRow` en la app). */
export const FriendRow = ({ name, url, onOpen }: { name: string; url?: string | null; onOpen: () => void }) => (
  <button type="button" onClick={() => { void hapticSelection(); onOpen(); }} className="flex min-h-[60px] w-full items-center gap-3 text-left active:opacity-60">
    <FriendFace name={name} url={url} />
    <span className="min-w-0 flex-1 truncate type-body font-semibold">{name}</span>
    <ChevronRight className="h-4 w-4 shrink-0 text-muted-foreground/60" strokeWidth={2.5} aria-hidden="true" />
  </button>
);

/** El ranking de la semana: puesto, cara, nombre y días; tocar a un amigo os compara (`RankingCard` en la app). */
function RankingCard({ ranking, faces, onOpen }: { ranking: Ranked[]; faces: Face[]; onOpen: (id: string) => void }) {
  return (
    <section aria-label="Esta semana" className="surface-card px-4 pb-2 pt-4">
      <p className="flex items-baseline justify-between gap-3"><span className="type-title3">Esta semana</span><span className="type-footnote text-muted-foreground">{weekLeft()}</span></p>
      <p className="mb-2 mt-1 type-subhead text-muted-foreground">{rankingLine(ranking)}</p>
      <ol>
        {ranking.map((item, i) => {
          const place = rankOf(ranking, item), first = place === 1 && item.workouts > 0;
          const row = (
            <>
              <span className={cn("w-6 shrink-0 text-center type-figure text-[20px]", first ? "text-[hsl(var(--brand))]" : "text-muted-foreground")}>{place}</span>
              <FriendFace name={item.name} url={faces.find((face) => face.friend_id === item.user_id)?.avatar_url} size={40} />
              <span className={cn("min-w-0 flex-1 truncate type-body", item.is_me ? "font-bold" : "font-semibold")}>{item.is_me ? "Tú" : item.name}</span>
              <span className="shrink-0 type-subhead tabular-nums text-muted-foreground"><span className="type-headline text-foreground">{item.workouts}</span> {item.workouts === 1 ? "día" : "días"}</span>
              <ChevronRight className={cn("h-4 w-4 shrink-0 text-muted-foreground/60", item.is_me && "invisible")} strokeWidth={2.5} aria-hidden="true" />
            </>
          );
          return (
            <li key={item.user_id} className={cn(i > 0 && "sep-t")}>
              {item.is_me
                ? <span className="flex min-h-[60px] items-center gap-3">{row}</span>
                : <button type="button" onClick={() => { void hapticSelection(); onOpen(item.user_id); }} className="flex min-h-[60px] w-full items-center gap-3 text-left active:opacity-60">{row}</button>}
            </li>
          );
        })}
      </ol>
    </section>
  );
}

/** Si tus amigos no ven tu nombre o tu foto, un botón para enseñarlos (los dos interruptores de Tu perfil). */
export function ShowMyFace({ faces, hasFriends, onDone }: { faces: Face[]; hasFriends: boolean; onDone: () => void }) {
  const [busy, setBusy] = useState(false);
  const me = faces.find((face) => face.is_me);
  if (!hasFriends || !me || me.visible) return null;
  const show = async () => {
    setBusy(true);
    const { error } = await supabase.from("profiles").update({ name_public: true, avatar_public: true }).eq("user_id", me.friend_id);
    setBusy(false);
    if (error) { toast.error("No se pudo cambiar. Inténtalo de nuevo."); return; }
    toast.success("Tus amigos ya ven tu nombre y tu foto.");
    onDone();
  };
  return <Button type="button" variant="secondary" size="lg" className="w-full" disabled={busy} onClick={() => void show()}>Que mis amigos vean mi nombre y mi foto</Button>;
}

/** Quitar a un amigo; falso si no se pudo. */
export const removeFriend = async (friend: string): Promise<boolean> => !(await rpc("remove_friend", { p_friend: friend })).error;

/** «Amigos» en Ajustes: cómo vais esta semana y, debajo, cómo añadir a alguien (`FriendsSection` en la app). */
export function FriendsPanel({ social, onOpen }: { social: ReturnType<typeof useFriends>; onOpen: (id: string) => void }) {
  const { friends, ranking, faces, load } = social;
  return (
    <div className="flex flex-col gap-4">
      <FriendRequests social={social} />
      {friends.length > 0 && (ranking.length > 1
        ? <RankingCard ranking={ranking} faces={faces} onOpen={onOpen} />
        : <ul className="surface-card px-4">{friends.map((friend, i) => <li key={friend.friend_id} className={cn(i > 0 && "sep-t")}><FriendRow name={friend.name} url={faces.find((face) => face.friend_id === friend.friend_id)?.avatar_url} onOpen={() => onOpen(friend.friend_id)} /></li>)}</ul>)}
      <ShowMyFace faces={faces} hasFriends={friends.length > 0} onDone={() => void load()} />
      <AddFriendCard social={social} />
      <p className="px-1 type-footnote text-muted-foreground">Tus amigos ven los días que entrenas y tu nivel por músculo. Nunca tus kilos ni tus ejercicios.</p>
    </div>
  );
}
