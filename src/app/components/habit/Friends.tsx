import { useCallback, useEffect, useState, type ReactNode } from "react";
import { Check, Circle, CircleCheck, Copy, Share, UserPlus, X, ChevronRight } from "lucide-react";
import { toast } from "sonner";
import { Button } from "@/shared/components/ui/button";
import { supabase } from "@/shared/integrations/supabase/client";
import { addFriend, cleanFriendCode, friendInvite } from "@/shared/lib/friendCode";
import { avatarSrc } from "@/shared/lib/avatarChoices";
import { addDays, toYmd } from "@/shared/lib/habit";
import { muscleRanks } from "@/shared/lib/muscleRanks";
import { buildExerciseHistory, type WorkoutLogRecord } from "@/shared/lib/workoutMetrics";
import { cn } from "@/shared/lib/utils";

/** Un puesto del ranking de la semana (`get_friend_ranking`). */
export interface Ranked { user_id: string; name: string; workouts: number; is_me: boolean }
/** Puesto con empates: quien lleva los mismos entrenos comparte número. */
export const rankOf = (list: Ranked[], item: Ranked) => 1 + list.filter((other) => other.workouts > item.workouts).length;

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

/** Comparte tu código para invitar; sin menú de compartir, lo copia. */
export async function shareFriendCode(code: string) {
  const text = friendInvite(code);
  try {
    if (navigator.share) await navigator.share({ text });
    else { await navigator.clipboard.writeText(text); toast.success("Invitación copiada"); }
  } catch (error) {
    if (!(error instanceof DOMException && error.name === "AbortError")) toast.error("No se pudo compartir.");
  }
}
/** Publica tu nivel por músculo para tus amigos; sin la función en el servidor, nada. */
export const publishRanks = (levels: Record<string, number>) => { void Promise.resolve(rpc("set_my_muscle_levels", { p_levels: levels })).catch(() => undefined); };
/** Tu nivel por músculo, al día para tus amigos sin tener que abrir Progreso: al entrar y tras cada entreno (`MuscleRank.sync` en la app). */
export async function syncMuscleRanks(userId: string, stamp: string) {
  const key = `autopilot:ranks-synced:${userId}`;
  const value = `${toYmd(new Date())}|${stamp}`;
  try { if (localStorage.getItem(key) === value) return; } catch { /* bloqueado */ }
  const { data, error } = await supabase.from("workout_logs").select("exercise_name, logged_at, sets_completed")
    .eq("user_id", userId).gte("logged_at", toYmd(addDays(-370, new Date()))).order("logged_at", { ascending: false }).limit(1000);
  if (error || !data?.length) return;
  publishRanks(muscleRanks(buildExerciseHistory(data as WorkoutLogRecord[])));
  try { localStorage.setItem(key, value); } catch { /* sin espacio */ }
}
/** El nivel por músculo de un amigo; vacío si aún no lo tiene. */
export async function friendRanks(friend: string): Promise<Record<string, number>> {
  const { data, error } = await rpc("get_friend_muscle_levels", { p_friend: friend });
  return !error && data && typeof data === "object" ? data as Record<string, number> : {};
}

/** Añadir a alguien con su código (`FriendCodeField` en la app). Vale pegar la invitación entera. */
export function FriendCodeField({ onAdded }: { onAdded: () => void }) {
  const [input, setInput] = useState("");
  const [busy, setBusy] = useState(false);
  const add = async () => {
    setBusy(true);
    const result = await addFriend(input);
    setBusy(false);
    if (result === "error") { toast.error("No se pudo añadir. Inténtalo de nuevo."); return; }
    if (result === "missing") { toast.error("Ese código no existe o es el tuyo."); return; }
    toast.success("Ya entrenáis juntos.");
    setInput("");
    onAdded();
  };
  return (
    <form onSubmit={(event) => { event.preventDefault(); void add(); }}>
      <label htmlFor="friend-code" className="sr-only">Código de tu amigo</label>
      <span className="flex gap-2">
        <input id="friend-code" value={input} onChange={(event) => setInput(event.target.value)} placeholder="Código de tu amigo"
          autoCapitalize="characters" autoComplete="off" autoCorrect="off" spellCheck={false} className="h-12 min-w-0 flex-1 rounded-[14px] bg-secondary px-4 type-body placeholder:text-muted-foreground" />
        <Button type="submit" variant="secondary" className="h-12 px-5" disabled={busy || !cleanFriendCode(input)}>Añadir</Button>
      </span>
    </form>
  );
}

/** Tu código en Ajustes, como el de un clan: se copia de un toque y se comparte para invitar (`FriendCodeCard` en la app). */
export function FriendCodeCard({ code, onOpen, onAdded }: { code: string; onOpen: () => void; onAdded: () => void }) {
  const [copied, setCopied] = useState(false);
  const copy = async () => {
    try { await navigator.clipboard.writeText(`#${code}`); } catch { toast.error("No se pudo copiar."); return; }
    setCopied(true);
    window.setTimeout(() => setCopied(false), 1600);
  };
  return (
    <section aria-label="Tu código de amigo" className="surface-card px-4 pb-4">
      <button type="button" onClick={onOpen} className="flex min-h-[52px] w-full items-center gap-2 text-left active:opacity-60">
        <span className="flex-1 type-headline">Amigos</span>
        <ChevronRight className="h-4 w-4 text-muted-foreground/70" strokeWidth={2.5} aria-hidden="true" />
      </button>
      <button type="button" onClick={() => void copy()} aria-label={`Copiar tu código ${code}`}
        className="sep-t flex min-h-[52px] w-full items-center gap-3 text-left transition-opacity active:opacity-60">
        <span className="type-body text-muted-foreground">Tu código</span>
        <span className="min-w-0 flex-1 truncate text-right type-headline tabular-nums tracking-wide">#{code}</span>
        {copied ? <Check className="h-[18px] w-[18px] text-[hsl(var(--brand))]" aria-hidden="true" /> : <Copy className="h-[18px] w-[18px] text-muted-foreground" aria-hidden="true" />}
      </button>
      <div className="sep-t pt-3"><FriendCodeField onAdded={onAdded} /></div>
      <Button type="button" variant="secondary" className="mt-2 h-12 w-full" onClick={() => void shareFriendCode(code)}><Share className="h-4 w-4" aria-hidden="true" /> Invitar a un amigo</Button>
    </section>
  );
}

/** Código y amigos; sin la función en el servidor, `code` queda en null y no se enseña nada. */
export function useFriends() {
  const [code, setCode] = useState<string | null>(null);
  const [friends, setFriends] = useState<Friend[]>([]);
  const [ranking, setRanking] = useState<Ranked[]>([]);
  const [faces, setFaces] = useState<Face[]>([]);
  const [loaded, setLoaded] = useState(false);

  const load = useCallback(async () => {
    const own = await rpc("get_friend_code");
    if (own.error || typeof own.data !== "string") { setLoaded(true); return; }
    setCode(own.data);
    const p_today = toYmd(new Date());
    const [list, week, face] = await Promise.all([rpc("get_friends", { p_today }), rpc("get_friend_ranking", { p_today }), rpc("get_friend_faces")]);
    const known = !face.error && Array.isArray(face.data) ? face.data as Face[] : [];
    setFaces(known);
    const nameOf = (id: string, name: string) => known.find((item) => item.friend_id === id)?.name ?? name;
    if (!week.error && Array.isArray(week.data)) setRanking((week.data as Ranked[]).map((item) => ({ ...item, name: nameOf(item.user_id, item.name) })));
    if (!list.error && Array.isArray(list.data)) setFriends((list.data as Friend[]).map((item) => ({ ...item, name: nameOf(item.friend_id, item.name) })));
    setLoaded(true);
  }, []);
  useEffect(() => { void load(); }, [load]);

  return { code, friends, ranking, faces, loaded, load };
}

/** El ranking de la semana: puesto, nombre y entrenos; tú, destacado (`RankingRow` en la app). */
export function RankingRows({ ranking, faces = [], limit = Infinity, children }: { ranking: Ranked[]; faces?: Face[]; limit?: number; children?: (item: Ranked) => ReactNode }) {
  const top = ranking.slice(0, limit);
  // Si no estás entre los que se ven, tu puesto ocupa la última fila.
  const me = ranking.find((item) => item.is_me);
  const shown = me && !top.includes(me) ? [...top.slice(0, -1), me] : top;
  return (
    <span className="flex flex-col gap-1">
      {shown.map((item) => {
        const place = rankOf(ranking, item), first = place === 1 && item.workouts > 0;
        return (
          <span key={item.user_id} className={cn("flex min-h-[52px] items-center gap-3 rounded-2xl px-2", item.is_me && "bg-secondary")}>
            <span className={cn("w-6 shrink-0 text-center type-figure text-[20px]", first ? "text-primary" : "text-muted-foreground")}>{place}</span>
            <FriendFace name={item.name} url={faces.find((face) => face.friend_id === item.user_id)?.avatar_url} />
            <span className="min-w-0 flex-1 truncate type-body font-semibold text-foreground">{item.is_me ? "Tú" : item.name}</span>
            <span className="shrink-0 type-subhead tabular-nums text-muted-foreground"><span className="type-headline text-foreground">{item.workouts}</span> {item.workouts === 1 ? "entreno" : "entrenos"}</span>
            {children?.(item)}
          </span>
        );
      })}
    </span>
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

export function FriendsPanel({ code, friends, ranking, faces, load }: ReturnType<typeof useFriends>) {
  const remove = async (friend: Friend) => {
    if (!window.confirm(`¿Quitar a ${friend.name}?`)) return;
    const { error } = await rpc("remove_friend", { p_friend: friend.friend_id });
    if (error) toast.error("No se pudo quitar. Inténtalo de nuevo.");
    else void load();
  };
  return (
      <div className="flex flex-col gap-4">
        {friends.length === 0
          ? <p className="type-footnote text-muted-foreground">Comparte tu código y veréis quién entrena más cada semana. Solo se ven los días entrenados y tu nivel por músculo: ni kilos ni ejercicios.</p>
          : ranking.length > 1 ? (
            <div>
              <RankingRows ranking={ranking} faces={faces}>
                {(item) => {
                  const friend = friends.find((f) => f.friend_id === item.user_id);
                  return friend ? (
                    <button type="button" aria-label={`Quitar a ${friend.name}`} onClick={() => void remove(friend)} className="-mr-2 flex h-11 w-9 shrink-0 items-center justify-center text-muted-foreground">
                      <X className="h-4 w-4" aria-hidden="true" />
                    </button>
                  ) : <span className="-mr-2 w-9 shrink-0" />;
                }}
              </RankingRows>
              <p className="mt-3 type-footnote text-muted-foreground">Cuentan los días entrenados desde el lunes. Cada semana se empieza de cero.</p>
            </div>
          ) : <ul>{friends.map((friend) => {
            const Icon = friend.trained_this_week ? CircleCheck : Circle;
            return (
              <li key={friend.friend_id} className="flex min-h-[52px] items-center gap-3">
                <FriendFace name={friend.name} url={faces.find((face) => face.friend_id === friend.friend_id)?.avatar_url} />
                <Icon className={cn("h-5 w-5 shrink-0", friend.trained_this_week ? "text-primary" : "text-muted-foreground")} aria-hidden="true" />
                <span className="min-w-0 flex-1">
                  <span className="block truncate type-body font-semibold">{friend.name}</span>
                  <span className="block type-footnote text-muted-foreground">{friend.trained_this_week ? "Ya ha entrenado esta semana" : "Aún no ha entrenado esta semana"}</span>
                </span>
                {friend.shared_weeks > 0 && <span className="shrink-0 type-footnote font-semibold text-primary">{friend.shared_weeks} sem. juntos</span>}
                <button type="button" aria-label={`Quitar a ${friend.name}`} onClick={() => void remove(friend)} className="flex h-11 w-11 shrink-0 items-center justify-center text-muted-foreground">
                  <X className="h-4 w-4" aria-hidden="true" />
                </button>
              </li>
            );
          })}</ul>}
        <ShowMyFace faces={faces} hasFriends={friends.length > 0} onDone={() => void load()} />
        <FriendCodeField onAdded={() => void load()} />
        <Button type="button" variant="secondary" size="lg" className="w-full" onClick={() => void shareFriendCode(code ?? "")}>
          <UserPlus className="h-4 w-4" aria-hidden="true" /> Invitar con mi código #{code}
        </Button>
      </div>
  );
}
