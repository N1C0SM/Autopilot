import type { LibraryRoutine } from "@/shared/lib/routineLibrary";

/** Publicar tus rutinas en la Comunidad (`CommunityPublishing` en la app). Migración `20261231100000_community_authors.sql`. */
export type PublishState = "public" | "review" | "draft";
export type CommunityStatus = {
  /** El nombre con el que se publican. */
  author: string | null;
  /** Un admin publica al momento; las demás esperan la revisión. */
  direct: boolean;
  /** Estado de cada rutina tuya publicada, por su clave. */
  routines: Record<string, PublishState>;
};
type Client = { rpc: (name: string, args?: Record<string, unknown>) => PromiseLike<{ data: unknown; error: { message?: string } | null }> };

/** null mientras las funciones no existan en la base (no se ofrece publicar). */
export async function fetchCommunityStatus(client: Client): Promise<CommunityStatus | null> {
  const { data, error } = await client.rpc("my_community_routines");
  return error || !(data as CommunityStatus | null)?.routines ? null : (data as CommunityStatus);
}

const REASONS: Record<string, string> = {
  name_required: "Pon tu nombre en Ajustes para publicarla: es el autor que se verá.",
  too_many: "Ya tienes 10 rutinas publicadas. Quita alguna para publicar otra.",
  rules_broken: "No cumple las reglas de la Comunidad: revisa las series de cada sesión.",
  invalid_routine: "Cada sesión necesita al menos un ejercicio para publicarla.",
};
export const publishError = (message?: string) => {
  const twin = message?.match(/duplicate_routine:(.+)/)?.[1];
  return twin ? `Ya hay una igual en la comunidad: «${twin.trim()}».` : REASONS[Object.keys(REASONS).find((key) => message?.includes(key)) ?? ""] ?? "No se pudo publicar. Comprueba la conexión e inténtalo de nuevo.";
};

export async function publishRoutine(client: Client, routine: LibraryRoutine): Promise<{ state: PublishState } | { error: string }> {
  const { data, error } = await client.rpc("publish_routine", {
    _source: routine.id, _name: routine.name, _days: routine.sessions,
    _cover: routine.sessions.find((session) => session.cover_url)?.cover_url ?? null,
  });
  return error ? { error: publishError(error.message) } : { state: data as PublishState };
}

export async function unpublishRoutine(client: Client, id: string): Promise<boolean> {
  const { error } = await client.rpc("unpublish_routine", { _source: id });
  return !error;
}

/** «Por Nicolás»: las de la casa no llevan autor y son de Autopilot. */
export const authorLine = (author?: string | null) => `Por ${author?.trim() || "Autopilot"}`;
