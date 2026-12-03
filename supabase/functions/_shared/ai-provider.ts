// Proveedor de IA compartido: Lovable AI, OpenAI, Claude o DeepSeek.
// Modo (app_secrets.AI_PROVIDER): "auto" usa los créditos de Lovable primero y, si no hay
// (sin saldo, clave ausente o error), cae a OpenAI y luego a Claude. "lovable" fuerza solo Lovable.
// DeepSeek es SOLO texto: no genera imágenes ni vídeos.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.95.0";

const LOVABLE = "https://ai.gateway.lovable.dev";
const OPENAI = "https://api.openai.com";
const DEEPSEEK = "https://api.deepseek.com";

export type AiMode = "auto" | "lovable" | "deepseek";
export type MediaProvider = "auto" | "openai" | "lovable";
type ProviderId = "openai" | "anthropic" | "deepseek" | "lovable" | "gemini";

export async function getAiConfig() {
  const svc = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const { data } = await svc.from("app_secrets").select("key, value").in("key", ["OPENAI_API_KEY", "ANTHROPIC_API_KEY", "ANTHROPIC_WORKSPACE_ID", "DEEPSEEK_API_KEY", "GEMINI_API_KEY", "AI_PROVIDER", "AI_TEXT_ORDER", "AI_MEDIA_PROVIDER", "AI_VIDEO_ENABLED"]);
  const get = (k: string): string => (data || []).find((r) => r.key === k)?.value?.trim() || "";
  const openaiKey = get("OPENAI_API_KEY") || Deno.env.get("OPENAI_API_KEY") || "";
  const anthropicKey = get("ANTHROPIC_API_KEY") || Deno.env.get("ANTHROPIC_API_KEY") || "";
  // Claves de Anthropic sin espacio de trabajo: exigen la cabecera anthropic-workspace-id.
  const anthropicWorkspace = get("ANTHROPIC_WORKSPACE_ID") || Deno.env.get("ANTHROPIC_WORKSPACE_ID") || "";
  const deepseekKey = get("DEEPSEEK_API_KEY") || Deno.env.get("DEEPSEEK_API_KEY") || "";
  // Gemini (clave gratuita de Google AI Studio): último recurso de texto y visión.
  const geminiKey = get("GEMINI_API_KEY") || Deno.env.get("GEMINI_API_KEY") || "";
  const rawMode = get("AI_PROVIDER");
  const mode: AiMode = rawMode === "lovable" ? "lovable" : rawMode === "deepseek" ? "deepseek" : "auto";
  const lovableKey = Deno.env.get("LOVABLE_API_KEY") || "";

  const openai = openaiKey ? (["openai"] as const) : [];
  const anthropic = anthropicKey ? (["anthropic"] as const) : [];
  const deepseek = deepseekKey ? (["deepseek"] as const) : [];
  const gemini = geminiKey ? (["gemini"] as const) : [];

  // Cadena de proveedores:
  //  - "auto"     -> Lovable -> OpenAI -> Claude -> DeepSeek
  //                  (los créditos de Lovable primero; si no quedan, tus claves)
  //  - "deepseek" -> DeepSeek primero para el TEXTO; las imágenes y los vídeos
  //                  se saltan DeepSeek (no puede generarlos) y siguen por
  //                  Lovable -> OpenAI.
  //  - "lovable"  -> solo Lovable.
  const defaultOrder: ProviderId[] =
    mode === "lovable" ? ["lovable"]
      : mode === "deepseek" ? [...deepseek, "lovable", ...openai, ...anthropic, ...gemini]
        // Claude primero (prioritario); Lovable, OpenAI, DeepSeek y Gemini de respaldo.
        : [...anthropic, "lovable", ...openai, ...deepseek, ...gemini];

  // Orden personalizado de TEXTO (app_secrets.AI_TEXT_ORDER, p. ej. "deepseek,openai").
  // Solo entran los proveedores listados y con clave; si queda vacío, Lovable como red de seguridad.
  const available: Record<ProviderId, boolean> = { openai: !!openaiKey, anthropic: !!anthropicKey, deepseek: !!deepseekKey, lovable: true, gemini: !!geminiKey };
  const rawTextOrder = get("AI_TEXT_ORDER");
  let order: ProviderId[] = defaultOrder;
  if (rawTextOrder) {
    const custom = rawTextOrder.split(",").map((s) => s.trim()).filter((p): p is ProviderId => p in available && available[p as ProviderId]);
    // Siempre con el resto detrás: un orden personalizado nunca deja la app sin IA.
    order = [...custom, ...defaultOrder.filter((p) => !custom.includes(p))];
  }

  // Motor de IMÁGENES/VÍDEOS (app_secrets.AI_MEDIA_PROVIDER): "auto" sigue la cadena,
  // "openai" fuerza OpenAI (con Lovable de respaldo), "lovable" solo Lovable.
  const rawMedia = get("AI_MEDIA_PROVIDER");
  const mediaProvider: MediaProvider = rawMedia === "openai" ? "openai" : rawMedia === "lovable" ? "lovable" : "auto";
  const mediaOrder: ProviderId[] =
    mediaProvider === "openai" ? (openaiKey ? ["openai", "lovable"] : ["lovable"])
      : mediaProvider === "lovable" ? ["lovable"]
        : order;

  // Interruptor global de generación de VÍDEO (app_secrets.AI_VIDEO_ENABLED = "0" lo pausa).
  const videoEnabled = get("AI_VIDEO_ENABLED") !== "0";

  return { mode, openaiKey, anthropicKey, anthropicWorkspace, deepseekKey, geminiKey, lovableKey, order, mediaOrder, mediaProvider, videoEnabled };
}

function toOpenAiModel(model: string, path: string): string | null {
  if (path.includes("/images/")) return "gpt-image-1";
  if (/image/.test(model)) return null; // generación de imagen por chat: solo Lovable
  if (/pro|gpt-6|gpt-5/.test(model)) return "gpt-4.1";
  return "gpt-4.1-mini";
}

/** Igual que fetch() hacia el gateway de Lovable, pero usa el proveedor configurado y cae al otro si no hay saldo. */
export async function aiFetch(url: string, init: RequestInit = {}): Promise<Response> {
  const cfg = await getAiConfig();
  const path = url.replace(LOVABLE, "");
  const body = typeof init.body === "string" ? JSON.parse(init.body) : null;
  // Imágenes y vídeos usan el motor de medios configurado; el texto usa el orden de texto.
  // Requests carrying photos (vision) also count as media: Claude/DeepSeek are text-only here.
  const hasImageInput = /"image_url"|"input_image"/.test(typeof init.body === "string" ? init.body : "");
  const isMedia = hasImageInput || path.includes("/images/") || path.includes("/video") || /image|video/.test(String(body?.model || ""));
  const chain = isMedia ? cfg.mediaOrder : cfg.order;
  let last: Response | null = null;
  for (let i = 0; i < chain.length; i++) {
    const p = chain[i];
    const headers = new Headers(init.headers);
    let reqBody = init.body;
    let target = url;
    if (p === "openai") {
      const m = body ? toOpenAiModel(String(body.model || ""), path) : "gpt-4.1-mini";
      if (!m) continue;
      const b = { ...body, model: m };
      delete b.reasoning_effort; delete b.reasoning; delete b.include; delete b.modalities;
      if (path.includes("/images/")) delete b.response_format;
      reqBody = JSON.stringify(b);
      target = OPENAI + path;
      headers.set("Authorization", `Bearer ${cfg.openaiKey}`);
      headers.delete("X-Lovable-AIG-SDK");
    } else if (p === "anthropic") {
      // Claude solo para texto vía su endpoint compatible con chat/completions.
      if (!path.includes("/chat/completions") || !body || /image/.test(String(body.model || ""))) continue;
      const b = { ...body, model: /pro|gpt-6|gpt-5/.test(String(body.model)) ? "claude-sonnet-4-5" : "claude-haiku-4-5" };
      delete b.reasoning_effort; delete b.reasoning; delete b.include; delete b.modalities; delete b.response_format;
      if (!b.max_tokens && !b.max_completion_tokens) b.max_tokens = 8000;
      reqBody = JSON.stringify(b);
      target = "https://api.anthropic.com" + path;
      headers.set("Authorization", `Bearer ${cfg.anthropicKey}`);
      headers.set("x-api-key", cfg.anthropicKey);
      headers.set("anthropic-version", "2023-06-01");
      if (cfg.anthropicWorkspace) headers.set("anthropic-workspace-id", cfg.anthropicWorkspace);
      headers.delete("X-Lovable-AIG-SDK");
    } else if (p === "deepseek") {
      // DeepSeek es OpenAI-compatible, pero SOLO texto: nunca imágenes ni vídeos.
      if (!path.includes("/chat/completions") || !body || /image|video/.test(String(body.model || ""))) continue;
      const b = { ...body, model: "deepseek-chat" };
      delete b.reasoning_effort; delete b.reasoning; delete b.include; delete b.modalities; delete b.response_format;
      reqBody = JSON.stringify(b);
      target = DEEPSEEK + path;
      headers.set("Authorization", `Bearer ${cfg.deepseekKey}`);
      headers.delete("X-Lovable-AIG-SDK");
    } else if (p === "gemini") {
      // Gemini por su endpoint compatible con OpenAI: texto y fotos (chat), no genera imágenes.
      if (!path.includes("/chat/completions") || !body || /image|video/.test(String(body.model || ""))) continue;
      const b = { ...body, model: "gemini-2.5-flash" };
      delete b.reasoning_effort; delete b.reasoning; delete b.include; delete b.modalities;
      reqBody = JSON.stringify(b);
      target = "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions";
      headers.set("Authorization", `Bearer ${cfg.geminiKey}`);
      headers.delete("X-Lovable-AIG-SDK");
    } else {
      headers.set("Authorization", `Bearer ${cfg.lovableKey}`);
    }
    const r = await fetch(target, { ...init, headers, body: reqBody });
    // Cualquier fallo pasa al siguiente proveedor (nunca se para la app por uno caído).
    if (r.ok || i === chain.length - 1) return r;
    console.warn(`AI provider ${p} failed [${r.status}], trying next`);
    last = r;
  }
  return last ?? fetch(url, init);
}
