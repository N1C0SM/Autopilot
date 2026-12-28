import { useCallback, useEffect, useState } from "react";
import { Circle, CircleCheck, UserPlus, X } from "lucide-react";
import { toast } from "sonner";
import { Button } from "@/shared/components/ui/button";
import { supabase } from "@/shared/integrations/supabase/client";
import { toYmd } from "@/shared/lib/habit";
import { cn } from "@/shared/lib/utils";

interface Friend { friend_id: string; name: string; trained_this_week: boolean; shared_weeks: number }

/** Las funciones llegan con `20261228170000_friends.sql`; los tipos generados aún no las conocen. */
const rpc = supabase.rpc.bind(supabase) as unknown as
  (fn: string, args?: Record<string, unknown>) => PromiseLike<{ data: unknown; error: unknown }>;

/** Código y amigos; sin la función en el servidor, `code` queda en null y no se enseña nada. */
export function useFriends() {
  const [code, setCode] = useState<string | null>(null);
  const [friends, setFriends] = useState<Friend[]>([]);

  const load = useCallback(async () => {
    const own = await rpc("get_friend_code");
    if (own.error || typeof own.data !== "string") return;
    setCode(own.data);
    const list = await rpc("get_friends", { p_today: toYmd(new Date()) });
    if (!list.error && Array.isArray(list.data)) setFriends(list.data as Friend[]);
  }, []);
  useEffect(() => { void load(); }, [load]);

  return { code, friends, load };
}

export function FriendsPanel({ code, friends, load }: ReturnType<typeof useFriends>) {
  const [input, setInput] = useState("");
  const [busy, setBusy] = useState(false);

  const add = async () => {
    setBusy(true);
    const { data, error } = await rpc("add_friend", { p_code: input });
    setBusy(false);
    if (error) { toast.error("No se pudo añadir. Inténtalo de nuevo."); return; }
    if (data !== true) { toast.error("Ese código no existe. Revísalo."); return; }
    toast.success("Ya entrenáis juntos.");
    setInput("");
    void load();
  };
  const remove = async (friend: Friend) => {
    if (!window.confirm(`¿Quitar a ${friend.name}?`)) return;
    const { error } = await rpc("remove_friend", { p_friend: friend.friend_id });
    if (error) toast.error("No se pudo quitar. Inténtalo de nuevo.");
    else void load();
  };
  const share = async () => {
    const text = `Entrena conmigo en Autopilot. Mi código de amigo es ${code}. https://autopilotplan.com`;
    try {
      if (navigator.share) await navigator.share({ text });
      else { await navigator.clipboard.writeText(text); toast.success("Código copiado"); }
    } catch (error) {
      if (!(error instanceof DOMException && error.name === "AbortError")) toast.error("No se pudo compartir.");
    }
  };

  return (
      <div className="flex flex-col gap-4">
        {friends.length === 0
          ? <p className="type-footnote text-muted-foreground">Comparte tu código. Solo veréis si el otro ha entrenado esta semana y vuestra racha juntos.</p>
          : <ul>{friends.map((friend) => {
            const Icon = friend.trained_this_week ? CircleCheck : Circle;
            return (
              <li key={friend.friend_id} className="flex min-h-[52px] items-center gap-3">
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
        <form className="flex gap-2" onSubmit={(event) => { event.preventDefault(); void add(); }}>
          <input value={input} onChange={(event) => setInput(event.target.value)} placeholder="Código de tu amigo" aria-label="Código de tu amigo"
            autoCapitalize="characters" autoComplete="off" className="h-11 min-w-0 flex-1 rounded-full bg-secondary px-4 type-body" />
          <button type="submit" disabled={busy || !input.trim()} className="min-h-11 px-3 type-subhead font-semibold text-primary disabled:opacity-40">Añadir</button>
        </form>
        <Button type="button" variant="secondary" size="lg" className="w-full" onClick={() => void share()}>
          <UserPlus className="h-4 w-4" aria-hidden="true" /> Compartir mi código: {code}
        </Button>
      </div>
  );
}
