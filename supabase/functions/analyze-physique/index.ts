import { errorMessage, jsonObject } from "../_shared/runtime-values.ts";
import { corsHeaders } from "https://esm.sh/@supabase/supabase-js@2.95.0/cors";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.95.0";
import { generateText } from "npm:ai";
import { createOpenAICompatible } from "npm:@ai-sdk/openai-compatible";
import { getAiConfig } from "../_shared/ai-provider.ts";
import { hasFullScan, toBasicScan } from "../_shared/scan-access.ts";
import { freeScanAt, markFreeScan } from "../_shared/scan-limit.ts";
import { getAuthedUser } from "../_shared/require-user.ts";
import { z } from "npm:zod";
import { jsonrepair } from "npm:jsonrepair@3";
import jpeg from "npm:jpeg-js@0.4.4";

// El modelo a veces devuelve "12-15%", "~14", "no estimable" o null.
// Extraemos el primer número válido; si no hay ninguno → undefined.
const toNum = (v: unknown): number | undefined => {
  if (typeof v === "number") return Number.isFinite(v) ? v : undefined;
  if (typeof v === "string") {
    const m = v.replace(",", ".").match(/-?\d+(\.\d+)?/);
    if (!m) return undefined;
    const n = Number(m[0]);
    return Number.isFinite(n) ? n : undefined;
  }
  return undefined;
};
const optNum = <T extends z.ZodType>(schema: T) => z.preprocess((v) => toNum(v), schema.optional());
const reqNum = <T extends z.ZodType>(fallback: number, schema: T) =>
  z.preprocess((v) => toNum(v) ?? fallback, schema);

// Recorta al rango permitido en vez de fallar si el modelo se sale.
const clampNum = (min: number, max: number) =>
  z.preprocess((v) => {
    const n = toNum(v);
    if (n == null) return undefined;
    return Math.min(max, Math.max(min, n));
  }, z.number().min(min).max(max).optional());

const AnalysisSchema = z.object({
  attractiveness: reqNum(5, z.number().min(0).max(10)),
  potential: reqNum(7, z.number().min(0).max(10)),
  physique: reqNum(5, z.number().min(0).max(10)),
  style: reqNum(5, z.number().min(0).max(10)),
  similarity: reqNum(0, z.number().min(0).max(100)),
  estimated_months: optNum(z.number().min(0).max(120)),
  improvements: z.preprocess(
    (val) => {
      if (!Array.isArray(val)) return val;
      return val
        .map((value: unknown) => {
          const item = typeof value === "string" ? value : jsonObject(value);
          if (typeof item === "string") return { label: item, priority: "Media" };
          if (!item || typeof item !== "object") return null;
          const label =
            item.label ?? item.point ?? item.area ?? item.title ?? item.name ?? item.text ?? item.description;
          const priority = item.priority ?? item.level ?? item.importance ?? "Media";
          if (!label || typeof label !== "string") return null;
          return { label: String(label), priority: String(priority) };
        })
        .filter(Boolean);
    },
    z.array(z.object({
      label: z.string(),
      priority: z.string(),
    })).max(6).default([]),
  ),
  summary: z.string(),
  confidence: clampNum(0, 100),
  views_detected: z.array(z.string()).max(3).optional(),
  photo_quality_notes: z.array(z.string()).max(4).optional(),
  months_without_plan: optNum(z.number().min(0).max(120)),
  months_with_plan: optNum(z.number().min(0).max(120)),
  headline_diagnosis: z.string().optional(),
  bottleneck: z.string().optional(),
  inferred_goal: z.string().optional(),
  inferred_focus: z.string().optional(),
  inferred_intensity: clampNum(1, 10),
  inferred_specific_goals: z.array(z.string()).max(5).optional(),
  locked_insights: z.array(z.object({
    label: z.string(),
    teaser: z.string(),
    category: z.string().optional(),
  })).max(10).optional(),

  // ===== Capa clínica nueva — diferencia clara vs ChatGPT =====
  body_composition: z.object({
    body_fat_pct: clampNum(3, 50),
    lean_mass_kg: clampNum(20, 120),
    weight_kg: clampNum(35, 180),
    somatotype: z.string().nullish().transform((v) => v ?? undefined),
    frame_size: z.string().nullish().transform((v) => v ?? undefined),
    fat_distribution: z.string().nullish().transform((v) => v ?? undefined),
  }).partial().optional(),

  muscle_breakdown: z.preprocess(
    (val) => {
      if (val == null) return undefined;
      // El modelo no siempre llama «group» al grupo (name, muscle, grupo…): normalizamos
      // y descartamos los que no traen nombre, en vez de tumbar el análisis entero.
      if (Array.isArray(val)) {
        return val.flatMap((item) => {
          const o = jsonObject(item);
          const group = [o.group, o.name, o.muscle, o.muscle_group, o.grupo, o.grupo_muscular, o.musculo, o["músculo"], o.zona, o.area, o.label]
            .find((g) => typeof g === "string" && g.trim());
          if (!group) return [];
          const score = toNum(o.score ?? o.puntuacion ?? o["puntuación"] ?? o.nota ?? o.rating) ?? 5;
          const verdict = [o.verdict, o.veredicto, o.lectura, o.note, o.comment, o.comentario].find((v) => typeof v === "string") ?? "";
          return [{ group, score, verdict }];
        });
      }
      if (typeof val === "object") {
        return Object.entries(val as Record<string, unknown>).map(([group, v]) => {
          if (v && typeof v === "object") {
            return {
              group: jsonObject(v).group ?? group,
              score: toNum(jsonObject(v).score) ?? 5,
              verdict: String(jsonObject(v).verdict ?? jsonObject(v).note ?? ""),
            };
          }
          return { group, score: toNum(v) ?? 5, verdict: "" };
        });
      }
      return val;
    },
    z.array(z.object({
      group: z.string(),
      score: reqNum(5, z.number().min(0).max(10)),
      verdict: z.string().nullish().transform((v) => v ?? ""),
    })).max(12).optional(),
  ),

  posture: z.object({
    issues: z.array(z.string()).max(5).optional(),
    severity: z.string().optional(),        // "leve" | "moderada" | "severa"
    note: z.string().optional(),
  }).partial().optional(),

  proportions: z.object({
    shoulder_to_waist_ratio: clampNum(1, 2), // ~1.4–1.7 ideal
    v_taper_score: clampNum(0, 10),
    symmetry_score: clampNum(0, 10),
    upper_lower_balance: z.string().optional(), // "tren superior dominante"…
    weakest_link: z.string().optional(),
  }).partial().optional(),

  genetic_markers: z.array(z.string()).max(5).optional(),

  protocol: z.object({
    training_days_per_week: clampNum(2, 7),
    weekly_sets_priority: clampNum(8, 30),
    weekly_sets_maintenance: clampNum(4, 20),
    calorie_adjustment_kcal: clampNum(-1000, 1000),
    protein_g_per_kg: clampNum(1, 3),
    cardio_minutes_per_week: clampNum(0, 600),
    key_lifts: z.array(z.string()).max(6).optional(),
    avoid: z.array(z.string()).max(4).optional(),
  }).partial().optional(),
});

type VisionProvider = {
  id: string;
  baseURL: string;
  apiKey: string;
  model: string;
  headers?: Record<string, string>;
};

/// Prueba los proveedores de visión en orden (Claude -> Lovable -> OpenAI -> Gemini gratis) hasta
/// que uno responda. Si fallan todos devuelve "" y el Scan sigue con la estimación por datos
/// (`estimateFromBiometrics`): el Scan nunca se para.
/** Por qué falló cada proveedor en la última lectura (sin claves), para decírselo al usuario. */
const visionFailures: string[] = [];

const generateVision = async (
  providers: VisionProvider[],
  args: { temperature: number; maxOutputTokens: number; system: string; messages: unknown },
): Promise<string> => {
  let lastError: unknown = null;
  visionFailures.length = 0;
  if (!providers.length) visionFailures.push("sin proveedor de IA configurado (añade la clave de Claude o la gratuita de Gemini en Admin → IA)");
  for (const p of providers) {
    try {
      const provider = createOpenAICompatible({ name: p.id, baseURL: p.baseURL, apiKey: p.apiKey, headers: p.headers });
      const { text } = await generateText({
        model: provider(p.model) as unknown as Parameters<typeof generateText>[0]["model"],
        temperature: args.temperature,
        maxOutputTokens: args.maxOutputTokens,
        system: args.system,
        messages: args.messages as NonNullable<Parameters<typeof generateText>[0]["messages"]>,
      });
      if (text?.trim()) return text;
      throw new Error("respuesta vacía");
    } catch (e) {
      lastError = e;
      console.warn(`[analyze-physique] proveedor ${p.id} falló: ${errorMessage(e)}`);
      visionFailures.push(`${p.id}: ${errorMessage(e).replace(/(sk|AIza)[-\w]{8,}/g, "…").slice(0, 140)}`);
    }
  }
  console.error(`[analyze-physique] todos los proveedores fallaron: ${errorMessage(lastError)}`);
  return "";
};

/**
 * Plan C sin IA: estimación con altura, peso, edad y sexo (IMC y fórmula de Deurenberg), marcada
 * como orientativa. Solo se usa si ningún proveedor de visión responde, para no dejar al usuario
 * sin resultado.
 */
const estimateFromBiometrics = (b: { gender?: string; height_cm?: number; weight_kg?: number; age?: number }) => {
  const h = Number(b.height_cm) || 0, w = Number(b.weight_kg) || 0, age = Number(b.age) || 30;
  const female = b.gender === "female";
  const bmi = h > 0 && w > 0 ? w / ((h / 100) ** 2) : null;
  const fat = bmi != null ? Math.max(female ? 14 : 6, Math.min(female ? 40 : 32, 1.2 * bmi + 0.23 * age - 10.8 * (female ? 0 : 1) - 5.4)) : null;
  const ideal = female ? 22 : 14;
  const physique = fat != null ? Math.max(3, Math.min(8, Math.round((8 - Math.abs(fat - ideal) / 3) * 10) / 10)) : 5;
  const lose = fat != null && fat > ideal + 4;
  const round1 = (n: number) => Math.round(n * 10) / 10;
  return {
    physique, potential: Math.min(10, round1(physique + 2)), attractiveness: physique, style: physique, similarity: 0,
    estimated: true, confidence: 20,
    headline_diagnosis: "Estimación por tus datos: el análisis por foto no está disponible ahora mismo.",
    bottleneck: lose ? "Bajar grasa corporal para que se vea el músculo" : "Ganar masa muscular con progresión de cargas",
    summary: "No hemos podido leer tus fotos en este momento, así que te damos una estimación orientativa con tu altura, peso y edad. Repite el scan más tarde para la lectura completa por foto.",
    improvements: lose
      ? [{ label: "Déficit moderado de 300-500 kcal", priority: "Alta" }, { label: "Fuerza 3-4 días por semana", priority: "Alta" }, { label: "Proteína alta en cada comida", priority: "Media" }]
      : [{ label: "Superávit ligero de 200-300 kcal", priority: "Alta" }, { label: "Sube cargas cada semana", priority: "Alta" }, { label: "Duerme 7-9 horas", priority: "Media" }],
    body_composition: fat != null ? { body_fat_pct: round1(fat), weight_kg: w, lean_mass_kg: round1(w * (1 - fat / 100)) } : undefined,
    views_detected: [],
  };
};

// Repara JSON cortado a medias (respuesta truncada): elimina el último fragmento
// incompleto y cierra las llaves/corchetes que queden abiertos.
const repairJson = (raw: string) => {
  let inStr = false, esc = false;
  const stack: string[] = [];
  let lastSafe = -1;
  for (let i = 0; i < raw.length; i++) {
    const c = raw[i];
    if (inStr) {
      if (esc) esc = false;
      else if (c === "\\") esc = true;
      else if (c === '"') inStr = false;
      continue;
    }
    if (c === '"') inStr = true;
    else if (c === "{" || c === "[") stack.push(c === "{" ? "}" : "]");
    else if (c === "}" || c === "]") stack.pop();
    if (!inStr && (c === "}" || c === "]" || c === ",")) lastSafe = i;
  }
  let out = raw;
  if (lastSafe >= 0) {
    out = raw.slice(0, raw[lastSafe] === "," ? lastSafe : lastSafe + 1);
    // Recalculamos la pila sobre el trozo recortado.
    return repairClose(out);
  }
  return repairClose(out);
};

const repairClose = (s: string) => {
  let inStr = false, esc = false;
  const stack: string[] = [];
  for (const c of s) {
    if (inStr) {
      if (esc) esc = false;
      else if (c === "\\") esc = true;
      else if (c === '"') inStr = false;
      continue;
    }
    if (c === '"') inStr = true;
    else if (c === "{") stack.push("}");
    else if (c === "[") stack.push("]");
    else if (c === "}" || c === "]") stack.pop();
  }
  return s + stack.reverse().join("");
};

const extractJson = (text: string) => {
  const cleaned = text.trim().replace(/^```(?:json)?\s*/i, "").replace(/\s*```$/i, "");
  const start = cleaned.indexOf("{");
  if (start === -1) throw new Error("Sin resultado del análisis");
  const end = cleaned.lastIndexOf("}");
  const candidate = end > start ? cleaned.slice(start, end + 1) : cleaned.slice(start);
  const attempts: Array<() => unknown> = [
    () => JSON.parse(candidate),
    () => JSON.parse(jsonrepair(candidate)),
    () => JSON.parse(jsonrepair(cleaned.slice(start))),
    () => JSON.parse(repairJson(cleaned.slice(start))),
    () => JSON.parse(jsonrepair(repairJson(cleaned.slice(start)))),
  ];
  let lastErr: unknown;
  for (const a of attempts) {
    try { return a(); } catch (e) { lastErr = e; }
  }
  throw lastErr;
};

const INCOMPLETE = "El análisis llegó incompleto. Vuelve a intentarlo.";
// Súbelo al cambiar el prompt o el esquema: los análisis guardados dejan de reutilizarse.
const SCAN_CACHE_VERSION = "v2";

// ===== Misma foto = mismo resultado, venga del dispositivo que venga =====
// Cada dispositivo reduce y comprime la foto a su manera (bytes distintos), así que la foto
// se reconoce por su contenido: miniatura 32×32 en grises. Probado con la misma foto
// reducida/recomprimida/con otro perfil de color (correlación ≥ 0,997) frente a fotos
// distintas (≤ 0,6) y retoques de la misma foto (~0,97, cuentan como distintas).
type PhotoPrint = { aspect: number; mean: number; thumb: string };
const PRINT_SIDE = 32;
const SAME_PHOTO = 0.99;

const photoPrint = (dataUrl: unknown): PhotoPrint | null => {
  if (typeof dataUrl !== "string") return null;
  const b64 = dataUrl.match(/^data:image\/jpe?g;base64,(.+)$/)?.[1];
  // Solo las fotos ya reducidas por la app (~1600 px): una de 12 Mpx costaría demasiada CPU.
  if (!b64 || b64.length > 3_000_000) return null;
  try {
    const bytes = Uint8Array.from(atob(b64), (c) => c.charCodeAt(0));
    const { width, height, data } = jpeg.decode(bytes, { useTArray: true, formatAsRGBA: false, maxMemoryUsageInMB: 128 });
    const sums = new Float64Array(PRINT_SIDE * PRINT_SIDE);
    const counts = new Uint32Array(PRINT_SIDE * PRINT_SIDE);
    for (let y = 0; y < height; y++) {
      const row = Math.min(PRINT_SIDE - 1, Math.floor((y * PRINT_SIDE) / height)) * PRINT_SIDE;
      for (let x = 0; x < width; x++) {
        const i = (y * width + x) * 3;
        const cell = row + Math.min(PRINT_SIDE - 1, Math.floor((x * PRINT_SIDE) / width));
        sums[cell] += 0.299 * data[i] + 0.587 * data[i + 1] + 0.114 * data[i + 2];
        counts[cell]++;
      }
    }
    const thumb = Uint8Array.from(sums, (sum, cell) => Math.round(sum / Math.max(1, counts[cell])));
    return {
      aspect: Math.round((width / height) * 1000) / 1000,
      mean: thumb.reduce((a, b) => a + b, 0) / thumb.length,
      thumb: btoa(String.fromCharCode(...thumb)),
    };
  } catch {
    return null;
  }
};

const thumbValues = (b64: unknown) =>
  typeof b64 === "string" ? Array.from(atob(b64), (c) => c.charCodeAt(0)) : [];

const correlation = (a: number[], b: number[]) => {
  if (!a.length || a.length !== b.length) return 0;
  const ma = a.reduce((x, y) => x + y, 0) / a.length;
  const mb = b.reduce((x, y) => x + y, 0) / b.length;
  let num = 0, da = 0, db = 0;
  for (let i = 0; i < a.length; i++) {
    const x = a[i] - ma, y = b[i] - mb;
    num += x * y; da += x * x; db += y * y;
  }
  return da && db ? num / Math.sqrt(da * db) : 0;
};

const CORE_KEYS = new Set(["attractiveness", "potential", "physique", "style", "similarity", "summary"]);

// Un campo raro de la IA en una sección opcional (grupos, postura, protocolo…) no tumba el
// scan entero: se quita esa sección y se valida otra vez. Solo falla si falta lo básico.
const parseAnalysis = (raw: Record<string, unknown>) => {
  for (let attempt = 0; attempt < 8; attempt++) {
    const res = AnalysisSchema.safeParse(raw);
    if (res.success) return res.data;
    for (const issue of res.error.issues) {
      const key = issue.path[0];
      if (typeof key !== "string" || CORE_KEYS.has(key)) throw new Error(INCOMPLETE);
      console.warn(`[analyze-physique] sección descartada «${key}»: ${issue.message}`);
      delete raw[key];
    }
  }
  throw new Error(INCOMPLETE);
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  // El Scan es la puerta de entrada para visitantes sin cuenta: no exige sesión.
  // El abuso se frena con el límite por IP de abajo.

  try {
    // Per-IP rate limit to prevent AI credit exhaustion.
    const ip =
      req.headers.get("cf-connecting-ip") ||
      req.headers.get("x-forwarded-for")?.split(",")[0]?.trim() ||
      "unknown";
    const sb = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    );
    // Plus, entrenador y admin: análisis sin límite. Free con sesión: límite por cuenta (no por IP,
    // que comparten casas y móviles). Visitantes: límite por IP.
    const authed = await getAuthedUser(req);
    const unlimited = authed ? await hasFullScan(req, sb) : false;
    const { check, currentImage, backImage, objectiveImage, gender, height_cm, weight_kg, age } = await req.json();
    // Solo pregunta cuándo le toca el siguiente: no analiza nada ni cuenta.
    if (check) {
      return new Response(JSON.stringify({ next_at: authed && !unlimited ? await freeScanAt(sb, authed.id) : null }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    const key = authed ? `analyze-physique:user:${authed.id}` : `analyze-physique:${ip}`;
    const windowSec = 3600;
    const limit = unlimited ? Number.POSITIVE_INFINITY : authed ? 30 : 15;
    const sinceIso = new Date(Date.now() - windowSec * 1000).toISOString();
    const { count } = await sb
      .from("rate_limits")
      .select("id", { count: "exact", head: true })
      .eq("key", key)
      .gte("created_at", sinceIso);
    if ((count ?? 0) >= limit) {
      return new Response(JSON.stringify({ error: "Too many requests" }), {
        status: 429,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    await sb.from("rate_limits").insert({ key });

    if (!currentImage && !backImage) {
      return new Response(
        JSON.stringify({ error: "Sube al menos una foto (de delante o de atrás) para poder analizarla" }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } },
      );
    }

    // La IA varía entre lecturas aunque la foto sea idéntica: el primer análisis de cada foto se
    // guarda con su huella visual y se reutiliza, así la misma foto da siempre las mismas cifras.
    const sent = { front: currentImage, back: backImage, objective: objectiveImage };
    const prints: Record<string, PhotoPrint> = {};
    for (const [view, image] of Object.entries(sent)) {
      const print = image ? photoPrint(image) : null;
      if (print) prints[view] = print;
    }
    const views = Object.keys(sent).filter((v) => sent[v as keyof typeof sent]).join(",");
    const primary = prints.front ?? prints.back;
    // Solo si se reconocen todas las fotos enviadas (p. ej. no un PNG de una versión antigua).
    const cacheable = !!primary && Object.keys(prints).length === views.split(",").length;
    const respond = async (analysis: Record<string, unknown>) => {
      // Free y visitantes: scan básico (el detalle es de Plus). Se recorta aquí, no en la app.
      return new Response(JSON.stringify(unlimited ? analysis : toBasicScan(analysis)), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    };
    if (cacheable && primary) {
      const { data: rows } = await sb.from("scan_cache").select("prints, result")
        .eq("version", SCAN_CACHE_VERSION).eq("views", views)
        .gte("aspect", primary.aspect - 0.02).lte("aspect", primary.aspect + 0.02)
        .gte("mean", primary.mean - 12).lte("mean", primary.mean + 12)
        .order("created_at", { ascending: true }).limit(200);
      // El análisis más antiguo de esa foto es el que vale.
      const mine = Object.entries(prints).map(([view, p]) => [view, thumbValues(p.thumb)] as const);
      const hit = (rows ?? []).find((row: { prints?: Record<string, { thumb?: string }> }) =>
        mine.every(([view, values]) => correlation(values, thumbValues(row.prints?.[view]?.thumb)) >= SAME_PHOTO));
      if (hit?.result) return await respond(hit.result as Record<string, unknown>);
    }

    // Free: uno nuevo cada cuatro semanas. Una foto ya analizada (arriba) no gasta IA y siempre se puede volver a ver.
    const nextAt = authed && !unlimited ? await freeScanAt(sb, authed.id) : null;
    if (nextAt) {
      return new Response(JSON.stringify({ error: "scan_limit", next_at: nextAt }), {
        status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const aiCfg = await getAiConfig();
    const visionProviders: VisionProvider[] = [];
    // Claude primero (prioritario); luego Lovable, OpenAI y Gemini (gratis).
    if (aiCfg.anthropicKey) {
      visionProviders.push({ id: "anthropic", baseURL: "https://api.anthropic.com/v1", apiKey: aiCfg.anthropicKey, model: "claude-sonnet-4-5",
        headers: aiCfg.anthropicWorkspace ? { "anthropic-workspace-id": aiCfg.anthropicWorkspace } : undefined });
    }
    if (aiCfg.lovableKey) {
      visionProviders.push({
        id: "lovable",
        baseURL: "https://ai.gateway.lovable.dev/v1",
        apiKey: aiCfg.lovableKey,
        model: "google/gemini-2.5-flash",
        headers: { "Lovable-API-Key": aiCfg.lovableKey, "X-Lovable-AIG-SDK": "vercel-ai-sdk" },
      });
    }
    if (aiCfg.openaiKey) {
      visionProviders.push({ id: "openai", baseURL: "https://api.openai.com/v1", apiKey: aiCfg.openaiKey, model: "gpt-4.1-mini" });
    }
    if (aiCfg.geminiKey) {
      visionProviders.push({ id: "gemini", baseURL: "https://generativelanguage.googleapis.com/v1beta/openai", apiKey: aiCfg.geminiKey, model: "gemini-2.5-flash" });
    }

    // Describimos al modelo, en orden, exactamente qué imágenes recibe.
    const order: string[] = [];
    if (currentImage) order.push("vista FRONTAL del usuario");
    if (backImage) order.push("vista TRASERA del usuario");
    if (objectiveImage) order.push("físico OBJETIVO de referencia (no es el usuario)");

    const viewsText = order.map((d, i) => `imagen ${i + 1}: ${d}`).join("; ");
    const monthsRule = objectiveImage
      ? "Hay físico objetivo: incluye months_without_plan, months_with_plan y estimated_months como ESTIMACIONES aproximadas."
      : "NO hay físico objetivo: omite por completo months_without_plan, months_with_plan y estimated_months, y pon similarity = 0.";
    const coverageRule =
      currentImage && backImage
        ? "Tienes ambas vistas: valora cadena anterior y posterior."
        : currentImage
        ? "SOLO tienes la vista frontal: NO evalúes ni puntúes espalda alta, dorsales, deltoides posterior, glúteos ni isquios. Omite esos grupos de muscle_breakdown en lugar de inventarlos. IMPORTANTE: con esta única vista DEBES cubrir TODOS los grupos frontales visibles (Pecho, Deltoides, Brazos, Core/abdomen, Cuádriceps) — nunca te limites a uno o dos grupos: cada uno con su lectura y su score. Di en summary que falta la vista de espalda."
        : "SOLO tienes la vista trasera: NO evalúes ni puntúes pecho, abdomen, bíceps ni cuádriceps desde delante. Omite esos grupos de muscle_breakdown en lugar de inventarlos. IMPORTANTE: con esta única vista DEBES cubrir TODOS los grupos posteriores visibles (Espalda alta, Dorsales, Deltoides posterior, Tríceps, Cadena posterior glúteo+isquio, Gemelos) — nunca te limites a uno o dos grupos: cada uno con su lectura y su score. Di en summary que falta la vista frontal.";

    const anchorNotes: string[] = [];
    if (gender) anchorNotes.push(`género: ${gender === "female" ? "mujer" : "hombre"}`);
    if (height_cm) anchorNotes.push(`altura: ${height_cm} cm`);
    if (weight_kg) anchorNotes.push(`peso real en báscula: ${weight_kg} kg`);
    if (age) anchorNotes.push(`edad: ${age} años`);
    const anchorsText = anchorNotes.length > 0
      ? `DATOS BIOMÉTRICOS DE REFERENCIA: ${anchorNotes.join(", ")}. Úsalos como ancla fija para no contradecir su peso ni altura.`
      : "No se aportaron datos biométricos previos: estima por proporción visual estandarizada.";

    const userContent: Array<{ type: "text"; text: string } | { type: "image"; image: string }> = [
      {
        type: "text",
        text: `Recibes ${order.length} imagen(es) — ${viewsText}. ${coverageRule} ${monthsRule} ${anchorsText} Devuelve una orientación visual honesta, clínicamente consistente y útil en español, sin lenguaje médico.`,
      },
    ];
    if (currentImage) userContent.push({ type: "image", image: currentImage });
    if (backImage) userContent.push({ type: "image", image: backImage });
    if (objectiveImage) userContent.push({ type: "image", image: objectiveImage });

    const text = await generateVision(visionProviders, {
      temperature: 0,
      maxOutputTokens: 4000,
      system:
        [
          'Eres un scanner profesional de composición corporal y biomecánica con base de datos de miles de físicos reales (culturistas natural, atletas, población general). NO eres ChatGPT: tu valor es la PRECISIÓN CLÍNICA Y REPRODUCIBLE — números concretos, diagnóstico por grupo muscular, postura, proporciones, y un protocolo accionable. Evita generalidades vacías; cada frase debe poder defenderse mirando la foto.',
          'REGLA DE CONSISTENCIA DETERMINISTA: Tu análisis debe ser consistente y reproducible. No varíes las puntuaciones arbitrariamente entre lecturas similares. Utiliza criterios objetivos de corte muscular e iluminación.',
          'CRITERIOS ANCLA DE % GRASA (Hombres): <9% vascularidad en core y estrías visibles; 9-11% 6-pack nítido y serratos; 12-14% pared abdominal visible con leve tejido adiposo bajo; 15-18% abdomen plano sin corte profundo; 19-22% abdomen redondeado sin definición; >22% grasa abdominal pronunciada.',
          'CRITERIOS ANCLA DE % GRASA (Mujeres): <16% definición de competición; 16-19% línea alba marcada y deltoides limpios; 20-23% vientre plano atlético; 24-27% complexión sana media; >28% acumulación en caderas/abdomen.',
          'Si se proporciona el peso real (weight_kg), body_composition.weight_kg DEBE coincidir con dicho peso real (o +/- 0.5 kg), y lean_mass_kg debe calcularse exactamente como weight_kg * (1 - (body_fat_pct / 100)).',
          'Recibes 1 o 2 fotos del usuario (y opcionalmente una tercera de físico OBJETIVO). El texto del usuario te dice, en orden, qué vista es cada imagen (FRONTAL o TRASERA). FRONTAL: pecho, deltoides anterior/medial, bíceps, abdomen, oblicuos, cuádriceps, simetría frontal. TRASERA: trapecio, dorsales, romboides, deltoides posterior, tríceps, espalda baja, glúteos, isquios, postura. Valora SOLO lo visible en las vistas recibidas; nunca puntúes ni menciones como observado un grupo que no se ve.',
          'Devuelve SOLO JSON válido, sin markdown ni texto extra. Todo en español neutro.',
          'SCORES honestos (no infles): attractiveness/potential/physique/style 0-10. similarity 0-100 (0 si no hay objetivo). NO devuelvas percentile ni aesthetic_age: no son mediciones validadas. confidence 0-100: tu confianza real según número de vistas, luz y calidad (una sola vista o mala luz → máximo 60). views_detected: array con las vistas recibidas y usadas ("frontal", "trasera"). photo_quality_notes: hasta 3 notas si algo limita el análisis (poca luz, lejano, ropa ancha…).',
          'REGLA DE MESES: incluye months_without_plan / months_with_plan / estimated_months SOLO si hay foto objetivo. Sin objetivo, omite las tres claves. Con objetivo: months_without_plan 18-60 (pesimista), months_with_plan 3-18 (rápido), estimated_months = months_with_plan.',
          'headline_diagnosis: UNA frase contundente sobre lo que realmente se ve. bottleneck: el ÚNICO factor que más le frena, indicando de qué vista viene. improvements: 3-5 puntos priorizados (Alta/Media/Baja), solo sobre grupos visibles y repartidos entre grupos DISTINTOS (nunca 3 puntos sobre el mismo grupo). summary: 2-3 frases; si falta una vista, dilo explícitamente ("Vista trasera no disponible: no puedo valorar espalda ni glúteos" o "Vista frontal no disponible: no puedo valorar pecho ni abdomen").',
          'inferred_goal: "lose_weight"|"gain_muscle"|"recomp"|"improve_endurance"|"general_health". inferred_focus: "gimnasio"|"calistenia"|"mixto". inferred_intensity 1-10. inferred_specific_goals: 2-3 metas concretas. locked_insights: GENERA EXACTAMENTE 8 insights premium SIEMPRE, con label corto (3-5 palabras) y teaser intrigante de 1 frase que abra un loop de curiosidad SIN revelar el valor. Cubre estas 8 categorías obligatoriamente: 1) Ratio calórico exacto, 2) Volumen prioritario semanal, 3) Frecuencia óptima del músculo más débil, 4) Orden de ejercicios, 5) % grasa objetivo realista, 6) Semanas hasta primer hito visible, 7) Predicción de plateau, 8) Cardio mínimo efectivo. Cada item incluye category con uno de: "calorias"|"volumen"|"frecuencia"|"orden"|"grasa"|"hito"|"plateau"|"cardio".',
          '— CAPA CLÍNICA OBLIGATORIA (esto es lo que nos diferencia de ChatGPT, RELLÉNALA SIEMPRE): ',
          'body_composition: { body_fat_pct (rango realista 6-30 hombres, 14-38 mujeres), lean_mass_kg, weight_kg, somatotype ("ectomorfo"/"meso"/"endo" o híbridos), frame_size ("pequeño"/"medio"/"grande" según muñeca/clavícula), fat_distribution ("abdominal","uniforme","tren inferior","cara/cuello"…) }. Estima por proporción visual y sombras musculares; no digas que no puedes estimar.',
          'muscle_breakdown: array de objetos con EXACTAMENTE estas claves: [{ "group": "Pecho", "score": 6, "verdict": "…" }]; 4-8 grupos, SOLO los visibles en las vistas recibidas, y SIEMPRE cubriendo todos los grupos de cada vista recibida — SOLO frontal: los 5 "Pecho", "Deltoides", "Brazos", "Core/abdomen", "Cuádriceps"; SOLO trasera: "Espalda alta", "Dorsales", "Deltoides posterior", "Tríceps", "Cadena posterior (glúteo+isquio)", "Gemelos"; ambas vistas: 6-8 combinando anteriores y posteriores. PROHIBIDO devolver un único grupo (p. ej. solo "Pecho") cuando la vista recibida permite leer más: cada grupo visible debe aparecer con su score 0-10 y verdict de 1 frase específica ("Deltoide medio plano, falta de redondeo lateral evidente desde la frontal").',
          'posture: { issues (lista corta: "hombros adelantados", "cabeza adelantada", "anteversión pélvica", "asimetría hombro D-I", "cifosis dorsal"…), severity ("leve"/"moderada"/"severa"), note (1 frase) }.',
          'proportions: { shoulder_to_waist_ratio (1.0-1.9, ideal estético ~1.6), v_taper_score 0-10, symmetry_score 0-10, upper_lower_balance ("tren superior dominante"/"equilibrado"/"tren inferior dominante"), weakest_link (grupo concreto) }.',
          'genetic_markers: 2-4 strings sobre lo que la genética le DA o le QUITA ("clavículas anchas — ventaja para anchura de espalda", "inserción alta de bíceps — pico difícil de conseguir", "gemelo de inserción corta — limitará tamaño"). Sé honesto.',
          'protocol: { training_days_per_week (3-6), weekly_sets_priority (12-22 para grupo prioritario), weekly_sets_maintenance (6-12), calorie_adjustment_kcal (-500 a +500 según objetivo), protein_g_per_kg (1.6-2.4), cardio_minutes_per_week (60-300), key_lifts (3-5 ejercicios concretos: "Press militar de pie", "Remo Pendlay", "Hip thrust pesado"…), avoid (1-3 errores típicos suyos: "más de 10 min de cardio antes de pierna", "press inclinado >45°"…) }.',
          ...(objectiveImage ? ['HAY FÍSICO OBJETIVO: todo el diagnóstico es el camino del usuario hacia ESE físico. bottleneck = la mayor diferencia visible entre ambos. muscle_breakdown puntúa al usuario frente al objetivo (score bajo = grupo donde más le falta para parecerse). improvements y protocol (calorías, proteína, días, series del grupo prioritario y key_lifts) se eligen para cerrar esa distancia: si el objetivo es más magro, déficit; si tiene más masa, superávit y más volumen en los grupos que más le faltan.', 'objective_metrics: mide el físico OBJETIVO con los mismos criterios que al usuario, para compararlos fila a fila: { physique 0-10, body_fat_pct, shoulder_to_waist_ratio, v_taper_score 0-10, symmetry_score 0-10, muscle_breakdown: [{ "group", "score" }] con los MISMOS grupos que el del usuario, summary: 1-2 frases de lo que se ve en ese físico (puntos fuertes, nivel de grasa, proporciones) }. Y user_read: 1-2 frases de lo que se ve en el físico del USUARIO, con el mismo tono, para ponerlas debajo de cada foto.'] : []),
          'Sé clínico y específico. Si dudas entre dos valores, elige el más informativo y razonado; nunca dejes campos vacíos por precaución.',
        ].join(' '),
      messages: [{ role: "user", content: userContent }],
    });

    // Ninguna IA respondió: estimación por datos en vez de un error.
    if (!text.trim()) {
      return await respond({ ...estimateFromBiometrics({ gender, height_cm, weight_kg, age }), fallback_reason: visionFailures.join(" · ") } as Record<string, unknown>);
    }

    // A veces la respuesta llega como array (varios objetos o envuelta): fusionamos los objetos.
    let raw: unknown = extractJson(text);
    if (Array.isArray(raw)) {
      raw = raw
        .filter((x) => x && typeof x === "object" && !Array.isArray(x))
        .reduce((acc, x) => ({ ...acc, ...x }), {});
    }
    if (!raw || typeof raw !== "object") throw new Error("Sin resultado del análisis");
    // Las notas a veces llegan anidadas ("scores": {...}) o faltan. Nunca rellenar
    // con un 5 fijo: sacarlas del propio análisis para que la misma foto puntúe igual.
    {
      const r = raw as Record<string, unknown>;
      const nested = jsonObject(r.scores ?? r.score ?? r.puntuaciones) ?? {};
      for (const k of ["attractiveness", "potential", "physique", "style"]) {
        if (toNum(r[k]) == null && toNum((nested as Record<string, unknown>)[k]) != null) {
          r[k] = (nested as Record<string, unknown>)[k];
        }
      }
      const mb = Array.isArray(r.muscle_breakdown)
        ? (r.muscle_breakdown as unknown[]).map((m) => toNum(jsonObject(m)?.score)).filter((n): n is number => n != null)
        : [];
      const prop = jsonObject(r.proportions) ?? {};
      const extra = [toNum(prop.v_taper_score), toNum(prop.symmetry_score)].filter((n): n is number => n != null);
      const pool = [...mb, ...extra];
      const avg = pool.length ? Math.round((pool.reduce((a, b) => a + b, 0) / pool.length) * 10) / 10 : undefined;
      if (toNum(r.physique) == null && avg != null) r.physique = avg;
      if (toNum(r.attractiveness) == null && avg != null) r.attractiveness = avg;
      if (toNum(r.style) == null && avg != null) r.style = avg;
      if (toNum(r.potential) == null && avg != null) r.potential = Math.min(10, Math.round((avg + 1) * 10) / 10);
      if (toNum(r.physique) == null) throw new Error(INCOMPLETE);
      if (typeof r.summary !== "string" || !r.summary.trim()) {
        r.summary = [r.headline_diagnosis, r.bottleneck].find((t) => typeof t === "string" && t.trim()) ?? "";
      }
    }
    const parsed = parseAnalysis(raw as Record<string, unknown>);

    // Si el modelo no devuelve prioridades usables, derivamos una del diagnóstico.
    if (!parsed.improvements?.length) {
      const fallback =
        parsed.bottleneck ||
        parsed.proportions?.weakest_link ||
        parsed.headline_diagnosis ||
        "Consolidar técnica y constancia";
      parsed.improvements = [{ label: fallback, priority: "Alta" }];
    }


    if (objectiveImage) {
      // Hay objetivo: aseguramos mínimos coherentes.
      if (typeof parsed.months_with_plan === "number") {
        parsed.months_with_plan = Math.max(1, Math.round(parsed.months_with_plan));
      }
      if (typeof parsed.months_without_plan === "number") {
        parsed.months_without_plan = Math.max(
          (parsed.months_with_plan ?? 1) + 1,
          Math.round(parsed.months_without_plan),
        );
      }
      if (typeof parsed.estimated_months === "number") {
        parsed.estimated_months = Math.max(1, Math.round(parsed.estimated_months));
      } else if (typeof parsed.months_with_plan === "number") {
        parsed.estimated_months = parsed.months_with_plan;
      }
    } else {
      // Sin objetivo: no tiene sentido hablar de meses al objetivo. Los borramos.
      delete parsed.months_with_plan;
      delete parsed.months_without_plan;
      delete parsed.estimated_months;
      parsed.similarity = 0;
    }

    // Sin la tabla (migración aún sin aplicar) el scan funciona igual, solo sin reutilizar.
    if (cacheable && primary) {
      await sb.from("scan_cache").insert({
        version: SCAN_CACHE_VERSION, views, aspect: primary.aspect, mean: primary.mean, prints, result: parsed,
      });
    }
    // Solo cuenta si ha salido bien.
    if (authed && !unlimited) await markFreeScan(sb, authed.id);
    return await respond(parsed as Record<string, unknown>);
  } catch (e: unknown) {
    console.error("analyze-physique error:", e);
    // Nunca un volcado técnico (JSON de validación, trazas) hacia la app.
    const message = errorMessage(e).trim();
    const safe = message && !/^[[{]/.test(message) ? message : "No se pudo analizar la foto";
    return new Response(JSON.stringify({ error: safe }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});