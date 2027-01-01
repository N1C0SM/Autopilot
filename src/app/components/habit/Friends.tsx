import { useCallback, useEffect, useState, type ReactNode } from "react";
import { Check, ChevronDown, ChevronRight } from "lucide-react";
import { toast } from "sonner";
import { Button } from "@/shared/components/ui/button";
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuTrigger } from "@/shared/components/ui/dropdown-menu";
import { supabase } from "@/shared/integrations/supabase/client";
import { ADD_ANSWERS, addFriend, answerRequest, cleanUsername, linkCode, NAME_ANSWERS, saveUsername, type FriendRequest } from "@/shared/lib/friendInvites";
import { avatarSrc } from "@/shared/lib/avatarChoices";
import { historyAchievements, publishMedals } from "@/shared/lib/friendShowcase";
import { addDays, toYmd } from "@/shared/lib/habit";
import { muscleRanks } from "@/shared/lib/muscleRanks";
import { buildExerciseHistory, type WorkoutLogRecord } from "@/shared/lib/workoutMetrics";
import { cn } from "@/shared/lib/utils";
import { hapticNotify, hapticSelection, hapticTap } from "@/shared/lib/native";
import { lastWeekLine, loadBoard, periodLeft, RANK_METRICS, RANK_PERIODS, rankBy, type RankMetric, unitText, rankingLine, rankOf, SOCIAL_PLUS, socialPlusLine, type RankBoard, type RankPeriod } from "@/shared/lib/friendRanking";
import { SegmentThumb } from "@/shared/components/ui/tabs";
import { PlusBadge } from "@/shared/components/ui/plus-badge";
import { usePlanAvailability } from "@/shared/lib/planCatalog";
import { OPEN_PLUS } from "@/shared/lib/plusWelcome";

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

/** Publica tu nivel por músculo para tus amigos; sin la función en el servidor, nada. */
export const publishRanks = (levels: Record<string, number>) => { void Promise.resolve(rpc("set_my_muscle_levels", { p_levels: levels })).catch(() => undefined); };
/** Lo que llevas hecho, de tus series guardadas; vacío sin entrenos o sin red. */
async function myHistory(userId: string) {
  const { data, error } = await supabase.from("workout_logs").select("exercise_name, logged_at, sets_completed")
    .eq("user_id", userId).gte("logged_at", toYmd(addDays(-370, new Date()))).order("logged_at", { ascending: false }).limit(1000);
  return error || !data?.length ? {} : buildExerciseHistory(data as WorkoutLogRecord[]);
}
export const myRanks = async (userId: string): Promise<Record<string, number>> => muscleRanks(await myHistory(userId));
/** Tu nivel por músculo y tus medallas, al día para tus amigos sin tener que abrir Progreso: al entrar y tras cada entreno (`MuscleRank.sync` en la app). */
export async function syncMuscleRanks(userId: string, stamp: string) {
  const key = `autopilot:ranks-synced-3:${userId}`;
  const value = `${toYmd(new Date())}|${stamp}`;
  try { if (localStorage.getItem(key) === value) return; } catch { /* bloqueado */ }
  const history = await myHistory(userId), ranks = muscleRanks(history);
  if (!Object.keys(ranks).length) return;
  publishRanks(ranks);
  publishMedals(historyAchievements(history).unlocked.map((a) => a.id));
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
        <input id="friend-username" value={input} onChange={(event) => { setInput(event.target.value); setNote(null); }} placeholder="@usuario"
          autoCapitalize="none" autoComplete="off" autoCorrect="off" spellCheck={false} className="h-12 min-w-0 flex-1 rounded-[14px] bg-secondary px-4 type-body placeholder:text-muted-foreground" />
        <Button type="submit" className="h-12 px-5" disabled={busy || !ready}>Añadir</Button>
      </span>
      {note && <p role="status" className="mt-2 type-footnote text-muted-foreground animate-in fade-in">{note}</p>}
    </form>
  );
}

/** Tu nombre de usuario, debajo de tu nombre en Perfil; se cambia ahí mismo (`UsernameRow` en la app). */
export function UsernameRow({ username, onSaved }: { username: string; onSaved: (name: string) => void }) {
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
      <span className="type-body">Usuario</span>
      <span className="min-w-0 flex-1 truncate text-right type-body">@{username}</span>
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

/** «Añadir amigo»: por su nombre de usuario. Igual en Amigos y en Músculos (`AddFriendCard` en la app). */
export function AddFriendCard({ social, title }: { social: ReturnType<typeof useFriends>; /** Cuando la pantalla ya dice para qué es. */ title?: string }) {
  return (
    <section aria-label="Añadir amigo" className="surface-card flex flex-col gap-3 p-4">
      <h3 className="type-title3">{title ?? (social.friends.length ? "Añadir amigo" : "Entrena con un amigo")}</h3>
      {social.friends.length === 0 && <p className="type-subhead text-muted-foreground">Escribe su nombre de usuario. Os pasáis rutinas y montáis grupos.</p>}
      <AddFriendField onAdded={() => void social.load()} />
      {/* El tuyo, para poder decírselo; se cambia en Perfil. */}
      {social.username && <p className="select-text type-footnote text-muted-foreground">El tuyo es @{social.username}</p>}
    </section>
  );
}

/** Tus amigos y quién te lo ha pedido; sin las funciones en el servidor, `username` queda en null y no se enseña nada. */
export function useFriends() {
  const [username, setUsername] = useState<string | null>(null);
  const [requests, setRequests] = useState<FriendRequest[]>([]);
  const [friends, setFriends] = useState<Friend[]>([]);
  /** El ranking con tus amigos; `plus` falso, es de Plus. */
  const [board, setBoard] = useState<RankBoard | null>(null);
  const [faces, setFaces] = useState<Face[]>([]);
  const [loaded, setLoaded] = useState(false);

  const load = useCallback(async () => {
    const p_today = toYmd(new Date());
    const [own, asked, list, next, face] = await Promise.all([rpc("my_username"), rpc("my_friend_requests"),
      rpc("get_friends", { p_today }), loadBoard(), rpc("get_friend_faces")]);
    if (own.error || typeof own.data !== "string") { setLoaded(true); return; }
    setUsername(own.data);
    if (!asked.error && Array.isArray(asked.data)) setRequests(asked.data as FriendRequest[]);
    const known = !face.error && Array.isArray(face.data) ? face.data as Face[] : [];
    setFaces(known);
    const nameOf = (id: string, name: string) => known.find((item) => item.friend_id === id)?.name ?? name;
    if (next) setBoard(next);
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

  return { username, setUsername, requests, answer, friends, board, faces, loaded, load };
}

/** Un amigo en una lista: su cara, su nombre y se abre (`FriendRow` en la app). */
export const FriendRow = ({ name, url, onOpen }: { name: string; url?: string | null; onOpen: () => void }) => (
  <button type="button" onClick={() => { void hapticSelection(); onOpen(); }} className="flex min-h-[60px] w-full items-center gap-3 text-left active:opacity-60">
    <FriendFace name={name} url={url} />
    <span className="min-w-0 flex-1 truncate type-body font-semibold">{name}</span>
    <ChevronRight className="h-4 w-4 shrink-0 text-muted-foreground/60" strokeWidth={2.5} aria-hidden="true" />
  </button>
);

/** El ranking por días entrenados, en la semana, el mes o siempre; tocar a un amigo os compara (`RankingCard` en la app). */
export function RankingCard({ board, faces, onOpen, opens = () => true }: { board: RankBoard; faces: Pick<Face, "friend_id" | "name" | "avatar_url">[]; onOpen: (id: string) => void; /** En un grupo hay quien no es amigo tuyo: ese no se abre. */ opens?: (id: string) => boolean }) {
  const [period, setPeriod] = useState<RankPeriod>("week");
  const [metric, setMetric] = useState<RankMetric>("days");
  const nameOf = (id: string) => faces.find((face) => face.friend_id === id)?.name ?? "Tu amigo";
  const ranking = rankBy(board.rows, period, nameOf, metric), last = metric === "days" && period === "week" ? lastWeekLine(board.rows, nameOf) : "";
  // Un servidor de antes solo cuenta los días.
  const metrics = board.rows.some((row) => row.muscles !== undefined) ? RANK_METRICS : [];
  return (
    <section aria-label="Ranking" className="surface-card shrink-0 px-4 pb-2 pt-4 animate-in fade-in">
      {metrics.length > 0 && <div role="tablist" aria-label="En qué" className="relative mb-4 flex h-10 items-center gap-1 rounded-full bg-[hsl(var(--segment-track,var(--secondary)))] p-1">
        <SegmentThumb />
        {metrics.map(({ id, label }) => (
          <button key={id} type="button" role="tab" aria-selected={metric === id} onClick={() => { void hapticSelection(); setMetric(id); }}
            className={cn("relative h-full flex-1 rounded-full type-subhead", metric === id ? "font-semibold text-foreground" : "text-muted-foreground")}>{label}</button>
        ))}
      </div>}
      {metric === "days" ? (
        <DropdownMenu>
          <span className="flex items-center justify-between gap-3">
            <DropdownMenuTrigger className="-my-2 flex min-h-11 items-center gap-1 type-title3 active:opacity-60">{RANK_PERIODS.find((item) => item.id === period)?.title}<ChevronDown className="h-4 w-4 text-muted-foreground" strokeWidth={2.5} aria-hidden="true" /></DropdownMenuTrigger>
            <span className="type-footnote text-muted-foreground">{periodLeft(period)}</span>
          </span>
          <DropdownMenuContent align="start">
            {RANK_PERIODS.map(({ id, title }) => <DropdownMenuItem key={id} onSelect={() => { void hapticSelection(); setPeriod(id); }}>{title}{period === id && <Check className="ml-auto h-4 w-4" aria-hidden="true" />}</DropdownMenuItem>)}
          </DropdownMenuContent>
        </DropdownMenu>
      ) : <p className="type-title3">{RANK_METRICS.find((item) => item.id === metric)?.title}</p>}
      <p className="mb-2 mt-1 type-subhead text-muted-foreground">{rankingLine(ranking, metric)}</p>
      <ol key={`${metric}-${period}`} className="animate-in fade-in">
        {ranking.map((item, i) => {
          const place = rankOf(ranking, item), first = place === 1 && item.workouts > 0, fixed = item.is_me || !opens(item.user_id);
          const row = (
            <>
              <span className={cn("w-6 shrink-0 text-center type-figure text-[20px]", first ? "text-[hsl(var(--brand))]" : "text-muted-foreground")}>{place}</span>
              <FriendFace name={item.name.replace("@", "")} url={faces.find((face) => face.friend_id === item.user_id)?.avatar_url} size={40} />
              <span className={cn("min-w-0 flex-1 truncate type-body", item.is_me ? "font-bold" : "font-semibold")}>{item.is_me ? "Tú" : item.name}</span>
              <span className="shrink-0 type-subhead tabular-nums text-muted-foreground"><span className="type-headline text-foreground">{item.workouts}</span> {unitText(metric, item.workouts)}</span>
              <ChevronRight className={cn("h-4 w-4 shrink-0 text-muted-foreground/60", fixed && "invisible")} strokeWidth={2.5} aria-hidden="true" />
            </>
          );
          return (
            <li key={item.user_id} className={cn(i > 0 && "sep-t")}>
              {fixed
                ? <span className="flex min-h-[60px] items-center gap-3">{row}</span>
                : <button type="button" onClick={() => { void hapticSelection(); onOpen(item.user_id); }} className="flex min-h-[60px] w-full items-center gap-3 text-left active:opacity-60">{row}</button>}
            </li>
          );
        })}
      </ol>
      {last && <p className="sep-t py-3 type-footnote text-muted-foreground">{last}</p>}
    </section>
  );
}

/** Sin Plus, en el sitio del ranking y la comparación: qué es y dónde se ve (`SocialPlusCard` en la app). */
export function SocialPlusCard({ where, names = [] }: { where: "friends" | "group" | "versus"; names?: string[] }) {
  const { plus } = usePlanAvailability();
  if (!plus) return null;
  return (
    <section aria-label={SOCIAL_PLUS.title} className="surface-card shrink-0 p-4">
      <p className="flex items-center justify-between gap-3"><span className="type-title3">{SOCIAL_PLUS.title}</span><PlusBadge /></p>
      <p className="mt-1 type-subhead text-muted-foreground">{socialPlusLine(where, names)}</p>
      <Button type="button" variant="secondary" size="lg" className="mt-4 w-full" onClick={() => { void hapticTap(); window.dispatchEvent(new Event(OPEN_PLUS)); }}>{SOCIAL_PLUS.button}</Button>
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
export function FriendsPanel({ social, onOpen, groups }: { social: ReturnType<typeof useFriends>; onOpen: (id: string) => void; groups?: ReactNode }) {
  const { friends, board, faces, load } = social, ranked = board?.plus && board.rows.length > 1;
  return (
    <div className="flex flex-col gap-4">
      <FriendRequests social={social} />
      {friends.length > 0 && (ranked
        ? <RankingCard board={board} faces={faces.map((face) => ({ ...face, name: face.name ?? friends.find((friend) => friend.friend_id === face.friend_id)?.name ?? null }))} onOpen={onOpen} />
        : <ul className="surface-card px-4">{friends.map((friend, i) => <li key={friend.friend_id} className={cn(i > 0 && "sep-t")}><FriendRow name={friend.name} url={faces.find((face) => face.friend_id === friend.friend_id)?.avatar_url} onOpen={() => onOpen(friend.friend_id)} /></li>)}</ul>)}
      {friends.length > 0 && board?.plus === false && <SocialPlusCard where="friends" names={friends.map((friend) => friend.name)} />}
      {groups}
      <ShowMyFace faces={faces} hasFriends={friends.length > 0} onDone={() => void load()} />
      <AddFriendCard social={social} />
      <p className="px-1 type-footnote text-muted-foreground">Tus amigos ven los días que entrenas y tu nivel por músculo. Tus medallas y tus rutinas, solo si las enciendes en Privacidad. Nunca tus kilos.</p>
    </div>
  );
}
