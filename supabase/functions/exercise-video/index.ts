import { jsonObject } from "../_shared/runtime-values.ts";
import { corsHeaders } from "https://esm.sh/@supabase/supabase-js@2.95.0/cors";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.95.0";
import { aiFetch, getAiConfig } from "../_shared/ai-provider.ts";

const json = (b: unknown, status = 200) =>
  new Response(JSON.stringify(b), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });

const GATEWAY = "https://ai.gateway.lovable.dev";
/**
 * Veo 3.1 Fast: admite foto como primer y último fotograma, clips de 4 s y no
 * añade sonido salvo que se pida. OpenAI retiró Sora 2 y su API de vídeos el
 * 24-09-2026, así que los vídeos van siempre por el AI Gateway de Lovable.
 */
const MODEL = "google/veo-3.1-fast";
/** Una repetición completa que empieza y acaba en la pose de la foto. */
const CLIP_SECONDS = 4;
const IMAGE_MODEL = "openai/gpt-image-2.5-sunburst";

/** Estilo visual maestro compartido por foto y vídeo (coherencia tipo Hevy/Symmetry). */
const STYLE = [
  "Setting: minimalist dark photo studio, matte charcoal rubber gym flooring, clean empty dark background, no clutter, no background people, no mirrors, no logos.",
  "Lighting: soft overhead studio lighting with subtle rim light defining muscle contours, Autopilot house look: warm amber color grade, deep crushed blacks, saturation about 85%, fine film grain, a soft pool of warm light on the athlete fading to pure black at the edges and the bottom third.",
  "Athlete: one lean athletic adult wearing fitted dark charcoal compression sportswear and minimalist flat training shoes.",
  "Framing: locked tripod shot at mid-torso height, full body always fully inside frame, 16:9.",
  "Prohibited: no text, no captions, no watermarks, no logos, no music, no on-screen graphics, no morphed or floating equipment, no extra limbs, no camera movement, no cuts.",
].join(" ");

/**
 * Versión del estilo visual actual. Súbela al cambiar STYLE o cameraAngle y
 * todos los medios anteriores quedarán marcados como "estilo antiguo" en el
 * admin (coincide con MEDIA_STYLE_VERSION en ExerciseLibrary.tsx).
 */
const MEDIA_STYLE_VERSION = 4;

/** Ángulo de cámara estandarizado según el patrón biomecánico. */
function cameraAngle(name: string, group: string): string {
  const n = `${name} ${group}`.toLowerCase();
  if (/sentadilla|squat|peso muerto|deadlift|zancada|lunge|hip thrust|pierna|glúteo|gluteo|bulgara|búlgara|prensa/.test(n)) {
    return "Camera angle: strict 90 degree side profile to show spine neutrality and depth.";
  }
  if (/press|fondo|dip|remo|row|dominada|pull|jalon|jalón|empuje|banca|militar|pecho|espalda|hombro/.test(n)) {
    return "Camera angle: 45 degree three-quarter front view to show bar path and elbow position.";
  }
  return "Camera angle: centered 45 degree medium shot focused on the working muscle.";
}


/**
 * Guía biomecánica por ejercicio (pose inicial, recorrido y ángulo), tomada como
 * referencia de técnica de bibliotecas públicas. Solo texto: nunca se copian sus
 * imágenes ni vídeos; el estilo sigue siendo el de Autopilot.
 */
const POSE_GUIDES: Array<[RegExp, string]> = [
  // Rediseño 12-2026: técnica exacta de los básicos (antes faltaban press de banca, sentadilla, etc.).
  [/press (de )?banca inclinad|incline bench/, "Incline barbell bench press: lying on a 30-45 degree incline bench, feet flat on the floor, shoulder blades retracted and slight arch. Grip slightly wider than shoulders, wrists stacked over elbows. Lower the bar under control to the upper chest just below the collarbones with elbows about 45-60 degrees from the torso, touch lightly, then press up and slightly back to full lockout over the shoulders. Barbell stays level, real plates, no bending bar. 90 degree side profile."],
  [/press (de )?banca|bench press(?! inclin)/, "Flat barbell bench press: lying on a flat bench, eyes under the bar, feet flat on the floor, shoulder blades pinched, natural arch, glutes on the bench. Grip slightly wider than shoulders, wrists straight over elbows. Unrack, lower the bar under control to the lower chest / nipple line with elbows about 45-70 degrees from the torso (never flared to 90), touch lightly, then press up in a slight J-curve to full lockout over the shoulders. Bar level, forearms vertical at the bottom, real steel plates, rigid bar. 90 degree side profile."],
  [/press (con )?mancuerna|dumbbell (bench|press)/, "Dumbbell bench press: lying on a bench, dumbbells at chest level, palms forward, forearms vertical. Press both dumbbells up and slightly together to full extension over the chest, then lower slowly until the elbows are just below bench level. Elbows about 45-60 degrees from the torso. 45 degree three-quarter view."],
  [/press militar|overhead press|press de hombro/, "Standing barbell overhead press: feet hip-width, bar in the front rack on the front delts, elbows slightly in front of the bar, glutes and core braced. Press the bar straight up, moving the head back then through, to lockout over mid-foot with biceps by the ears; lower to the collarbones. No leaning back. 90 degree side profile."],
  [/sentadilla(?! goblet| b[uú]lgara| hack)|back squat|^squat/, "Barbell back squat: bar on the upper traps, hands just outside the shoulders, feet shoulder-width, toes slightly out. Brace, sit hips back and down with knees tracking over the toes, neutral spine and chest up, until the hip crease is below the knee, then drive up to full standing. Heels stay down, bar moves over mid-foot. 90 degree side profile."],
  [/goblet/, "Goblet squat: holding one dumbbell vertically against the chest, feet shoulder-width. Squat down between the knees, torso upright, elbows inside the knees at the bottom, then stand up fully. 90 degree side profile."],
  [/peso muerto(?! rumano)|deadlift(?! romanian)/, "Conventional deadlift: feet hip-width, bar over mid-foot, shins touching the bar, hands just outside the legs, neutral spine, lats tight. Push the floor away, bar dragging up the legs, hips and shoulders rising together, to full lockout with hips extended (no leaning back); return the bar down the same path. 90 degree side profile."],
  [/dominada|pull.?up|chin.?up/, "Pull-up: dead hang from the bar, hands slightly wider than shoulders, legs straight or crossed. Pull the chest toward the bar by driving the elbows down, chin over the bar, no kipping or swinging, then lower to full arm extension. 45 degree three-quarter rear view."],
  [/jal[oó]n al pecho|lat pulldown/, "Lat pulldown: seated with thighs under the pads, wide overhand grip, slight lean back of about 15 degrees. Pull the bar to the upper chest driving the elbows down and back, chest up, then return to full arm extension under control. 45 degree three-quarter front view."],
  [/remo con barra|barbell row|pendlay/, "Bent-over barbell row: hinge at the hips to a torso angle of about 30-45 degrees, neutral spine, knees soft, overhand grip just outside the knees. Row the bar to the lower ribs, elbows close to the body, squeezing the shoulder blades, then lower to full extension. Torso stays still. 90 degree side profile."],
  [/remo con mancuerna|dumbbell row|remo unilateral(?! en polea)/, "One-arm dumbbell row: one knee and hand on a flat bench, back flat and parallel to the floor, dumbbell hanging under the shoulder. Row it to the hip with the elbow close to the body, then lower to full stretch. No torso rotation. 90 degree side profile."],
  [/remo en polea|seated cable row/, "Seated cable row: sitting upright, feet on the platform, knees slightly bent, neutral grip. Row the handle to the lower abdomen pulling the shoulder blades back, torso vertical, then extend the arms forward to a full stretch without rounding. 90 degree side profile."],
  [/fondos|\bdips?\b/, "Parallel bar dip: supported on straight arms on parallel bars, slight forward lean, legs bent and crossed. Lower until the upper arms are parallel to the floor with elbows tracking back, then press up to lockout. 90 degree side profile."],
  [/flexi[oó]n|push.?up/, "Push-up: hands slightly wider than shoulders, body in a straight line from head to heels, core tight. Lower the chest to just above the floor with elbows about 45 degrees from the torso, then push up to straight arms. Hips never sag. 90 degree side profile."],
  [/elevaci[oó]n(es)? lateral|lateral raise/, "Dumbbell lateral raise: standing tall, slight bend in the elbows, dumbbells at the sides. Raise the arms out to the sides to shoulder height leading with the elbows, pinkies level with thumbs, then lower slowly. No swinging. Straight-on front view."],
  [/curl (de )?b[ií]ceps|curl con barra|biceps curl|curl martillo|hammer curl/, "Standing biceps curl: upright posture, elbows pinned at the sides. Curl the weight up by flexing the elbows until the forearms are near vertical, then lower to full extension. Upper arms stay still, no hip swing. 45 degree three-quarter front view."],
  [/tr[ií]ceps en polea|pushdown|extensi[oó]n de tr[ií]ceps/, "Cable triceps pushdown: standing close to a high pulley, elbows pinned at the sides, slight forward lean. Extend the elbows to push the attachment down to full lockout, then let it rise until the forearms pass parallel. Upper arms stay still. 90 degree side profile."],
  [/prensa|leg press/, "45 degree leg press: back flat on the pad, feet shoulder-width mid-platform. Lower the platform until the knees reach about 90 degrees without the lower back rounding off the pad, then press back up without locking the knees hard. 90 degree side profile."],
  [/extensi[oó]n de cu[aá]driceps|leg extension/, "Leg extension machine: seated with the back against the pad, knees aligned with the machine pivot, roller on the lower shins. Extend the knees to full straight legs, pause, then lower under control to about 90 degrees. 90 degree side profile."],
  [/hip thrust|empuje de cadera/, "Barbell hip thrust: upper back on a bench, barbell padded over the hip crease, feet flat about hip-width, shins vertical at the top. Drive the hips up to full extension with a posterior pelvic tilt and chin tucked, then lower the hips toward the floor. 90 degree side profile."],
  [/zancada|lunge/, "Walking or static lunge: long stride, torso upright. Lower until the back knee nearly touches the floor and both knees are at about 90 degrees, front knee over the ankle, then drive back up through the front heel. 90 degree side profile."],
  [/face pull/, "Cable face pull: rope at upper chest to face height, standing tall. Pull the rope toward the face splitting the ends apart, elbows high and flared, finishing with external rotation (hands beside the ears), then return under control. 45 degree three-quarter view."],
  [/aperturas?|chest fly|pec deck/, "Chest fly: arms in a wide arc with a fixed slight elbow bend. Bring the hands together in front of the chest squeezing the pecs, then open back to a comfortable stretch level with the chest. Elbow angle never changes. 45 degree three-quarter front view."],
  [/plancha|plank/, "Front plank: forearms on the floor under the shoulders, body in a straight line from head to heels, glutes and abs tight, breathing steadily; hold the position with no sagging or piking. 90 degree side profile."],

  [/hack/, "Machine hack squat: back flat on the inclined pad, shoulders under the pads, feet shoulder-width mid-platform. Descend until thighs are parallel or below, knees tracking over toes, then drive up to near lockout. Strict 90 degree side profile."],
  [/b[uú]lgara|bulgarian/, "Bulgarian split squat: rear foot laces-down on a bench behind, front foot far forward, torso upright with dumbbells at the sides. Lower until the rear knee nearly touches the floor and the front thigh is parallel, front knee over the ankle, then push up through the front heel. Strict 90 degree side profile."],
  [/rumano|romanian/, "Romanian deadlift: standing, barbell at the thighs, knees softly bent. Hinge at the hips pushing them back, neutral spine, bar sliding along the legs to mid-shin with a hamstring stretch, then extend the hips back to standing. Strict 90 degree side profile."],
  [/curl femoral(?! sentado)|lying leg curl/, "Lying leg curl machine: prone on the bench, knees just off the pad edge, roller above the heels. Curl the heels toward the glutes without lifting the hips, then lower under control. 90 degree side profile."],
  [/gemelo|calf/, "Standing calf raise: balls of the feet on the edge of the platform, knees straight. Lower the heels into a full stretch, then rise onto the toes to full plantar flexion. 90 degree side profile, framed on the lower legs and full body."],
  [/jal[oó]n unilateral|single.?arm pulldown/, "Single-arm cable pulldown: half-kneeling facing the high pulley, one arm extended overhead. Pull the elbow down to the side of the ribs, then return to a full overhead stretch. 45 degree three-quarter front view."],
  [/remo en polea|seated cable row/, "Seated cable row: seated, feet on the platform, knees slightly bent, torso upright, close-grip handle at arm's length. Pull the handle to the lower abdomen squeezing the shoulder blades, elbows close to the body, then extend the arms forward. 90 degree side profile."],
  [/curl inclinado|incline curl/, "Incline dumbbell curl: seated back flat on a 45 degree incline bench, arms hanging straight down behind the torso, palms forward. Curl the dumbbells up keeping the upper arms still, then lower to full extension. 45 degree three-quarter front view."],
  [/face pull/, "Cable face pull: standing facing a pulley at head height with a rope. Pull the rope toward the face, elbows high and wide, hands ending beside the ears with external rotation, then return. 45 degree three-quarter rear view showing the rear shoulders."],
  [/p[aá]jaros|reverse fly|aperturas inversas/, "Reverse pec deck: seated facing the pad, chest against it, arms extended forward at shoulder height on the handles. Open the arms out to the sides in an arc until in line with the body, squeezing the rear shoulders, then return. 45 degree three-quarter rear view."],
  [/elevaci[oó]n lateral en m[aá]quina/, "Lateral raise machine: seated, pads against the outside of the upper arms. Raise the arms out to the sides up to shoulder height, then lower under control. Front view slightly from above."],
  [/press horizontal en m[aá]quina|chest press machine/, "Seated chest press machine: back against the pad, handles at mid-chest height. Press the handles forward to near full extension without locking, then return until a chest stretch. 45 degree three-quarter front view."],
  [/push.?up plus/, "Push-up plus: high plank on the hands, body in a straight line. At the top of a push-up, push the floor away further to protract the shoulder blades and round the upper back slightly, then let them retract. 90 degree side profile."],
  [/serratus punch/, "Serratus punch: lying supine, one arm holding a dumbbell straight up over the shoulder. Punch the weight toward the ceiling by lifting the shoulder blade off the floor without bending the elbow, then lower the shoulder back. 45 degree three-quarter side view."],
  [/reverse crunch|crunch inverso/, "Reverse crunch: lying supine, hands by the sides, hips and knees bent 90 degrees. Curl the pelvis up lifting the hips off the floor bringing the knees toward the chest, then lower slowly. 90 degree side profile."],
  [/ab wheel|rueda abdominal/, "Ab wheel rollout: kneeling, hands on the wheel under the shoulders. Roll forward extending the body with a braced core and no lower-back sag, then pull back to the start using the abs. 90 degree side profile."],
];

function poseGuide(name: string): string {
  const n = name.toLowerCase();
  const hit = POSE_GUIDES.find(([re]) => re.test(n));
  return hit ? ` Biomechanics: ${hit[1]}` : "";
}

const WEBP_DECODER_WASM = "https://cdn.jsdelivr.net/npm/@jsquash/webp@1.4.0/codec/dec/webp_dec.wasm";
const isWebp = (b: Uint8Array) =>
  b.length > 12 && String.fromCharCode(...b.subarray(0, 4)) === "RIFF" && String.fromCharCode(...b.subarray(8, 12)) === "WEBP";

/** WebP -> JPEG (calidad 90). Las fotos se guardan en WebP y Veo solo acepta PNG o JPEG. null si falla. */
async function webpToJpeg(bytes: Uint8Array): Promise<Uint8Array | null> {
  try {
    // El decodificador (wasm) devuelve un ImageData, que Deno no trae.
    const g = globalThis as { ImageData?: unknown };
    g.ImageData ??= class { constructor(public data: Uint8ClampedArray, public width: number, public height: number) {} };
    const { default: decode, init } = await import("npm:@jsquash/webp@1.4.0/decode.js");
    await init(await WebAssembly.compile(await (await fetch(WEBP_DECODER_WASM)).arrayBuffer()));
    const img = await decode(bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength));
    const { Image } = await import("https://deno.land/x/imagescript@1.3.0/mod.ts");
    const out = new Image(img.width, img.height);
    out.bitmap.set(img.data);
    return await out.encodeJPEG(90);
  } catch (e) {
    console.error(`webp->jpeg failed: ${(e as Error).message}`);
    return null;
  }
}

/**
 * La foto del ejercicio como primer y último fotograma (Veo: instance.image + instance.lastFrame),
 * en bytes base64 JPEG/PNG: Veo no acepta URLs ni WebP, así que la foto WebP se pasa a JPEG aquí.
 * null si la foto no sirve.
 */
async function loopFrame(url: string): Promise<{ bytesBase64Encoded: string; mimeType: string } | null> {
  const r = await fetch(url);
  if (!r.ok) return null;
  let b = new Uint8Array(await r.arrayBuffer());
  if (isWebp(b)) b = (await webpToJpeg(b)) ?? b;
  const mimeType = b[0] === 0x89 && b[1] === 0x50 ? "image/png" : b[0] === 0xff && b[1] === 0xd8 ? "image/jpeg" : "";
  if (!mimeType) return null;
  let bin = "";
  for (let i = 0; i < b.length; i += 0x8000) bin += String.fromCharCode(...b.subarray(i, i + 0x8000));
  return { bytesBase64Encoded: btoa(bin), mimeType };
}

type Job = { id: string; status: string; progress?: number; error?: { code: string; message: string } };

/** PNG/JPEG -> WebP (calidad 82, máx. 1280 px de ancho). null si falla. */
async function toWebp(bytes: Uint8Array): Promise<Uint8Array | null> {
  try {
    const { Image } = await import("https://deno.land/x/imagescript@1.3.0/mod.ts");
    const img = await Image.decode(bytes);
    if (img.width > 1280) img.resize(1280, Image.RESIZE_AUTO);
    const encode = jsonObject(img).encodeWEBP;
    if (typeof encode !== "function") return null;
    const encoded: unknown = await encode.call(img, 82);
    return encoded instanceof Uint8Array ? encoded : null;
  } catch (e) {
    console.error(`webp failed: ${(e as Error).message}`);
    return null;
  }
}

/**
 * Quita el fondo liso conectado con los bordes (el carbón de las imágenes antiguas o cualquier
 * color plano): relleno desde el borde con tolerancia al color medio del borde y un anillo de
 * 1 px semitransparente para que el contorno no quede dentado. Devuelve cuántos píxeles borró.
 * Mismo criterio que `clearWhiteBackground` de la web, pero para cualquier color de fondo.
 */
export function clearFlatBackground(px: Uint8Array | Uint8ClampedArray, w: number, h: number, tol = 30): number {
  const n = w * h;
  // Color del fondo: mediana de los píxeles del borde.
  const border: number[][] = [];
  for (let x = 0; x < w; x += 4) { border.push([...px.subarray(x * 4, x * 4 + 3)]); const b = ((h - 1) * w + x) * 4; border.push([...px.subarray(b, b + 3)]); }
  for (let y = 0; y < h; y += 4) { const l = y * w * 4; border.push([...px.subarray(l, l + 3)]); const r = (y * w + w - 1) * 4; border.push([...px.subarray(r, r + 3)]); }
  const med = [0, 1, 2].map((c) => border.map((p) => p[c]).sort((a, b) => a - b)[border.length >> 1]);
  const dist = (i: number) => {
    const p = i * 4;
    return Math.max(Math.abs(px[p] - med[0]), Math.abs(px[p + 1] - med[1]), Math.abs(px[p + 2] - med[2]));
  };
  const seen = new Uint8Array(n);
  const stack: number[] = [];
  const push = (i: number) => { if (!seen[i] && (px[i * 4 + 3] === 0 || dist(i) <= tol)) { seen[i] = 1; stack.push(i); } };
  for (let x = 0; x < w; x++) { push(x); push((h - 1) * w + x); }
  for (let y = 0; y < h; y++) { push(y * w); push(y * w + w - 1); }
  let cleared = 0;
  // Segunda pasada (modo claro): los restos casi negros pegados al fondo (viñeta, sombra) también
  // se van; sin ella quedaba un halo oscuro sobre blanco.
  const remnant = (i: number) => {
    const p = i * 4, hi = Math.max(px[p], px[p + 1], px[p + 2]), lo = Math.min(px[p], px[p + 1], px[p + 2]);
    return hi <= 40 && hi - lo <= 14;
  };
  const pushLoose = (i: number) => { if (!seen[i] && (px[i * 4 + 3] === 0 || dist(i) <= tol || remnant(i))) { seen[i] = 1; stack.push(i); } };
  while (stack.length) {
    const i = stack.pop()!;
    px[i * 4 + 3] = 0; cleared++;
    const x = i % w, y = (i / w) | 0;
    if (x > 0) pushLoose(i - 1);
    if (x < w - 1) pushLoose(i + 1);
    if (y > 0) pushLoose(i - w);
    if (y < h - 1) pushLoose(i + w);
  }
  // Contorno: los píxeles que tocan el fondo se funden según lo cerca que estén de su color.
  for (let i = 0; i < n; i++) {
    if (seen[i]) continue;
    const x = i % w, y = (i / w) | 0;
    const edge = (x > 0 && seen[i - 1]) || (x < w - 1 && seen[i + 1]) || (y > 0 && seen[i - w]) || (y < h - 1 && seen[i + w]);
    if (!edge) continue;
    const a = Math.max(0.35, Math.min(1, (dist(i) - tol) / (tol * 2)));
    px[i * 4 + 3] = Math.round(px[i * 4 + 3] * a);
  }
  return cleared;
}

/** ¿La imagen ya trae transparencia de verdad (más del 2 % de píxeles no opacos)? */
function hasAlpha(px: Uint8Array | Uint8ClampedArray): boolean {
  let clear = 0;
  for (let i = 3; i < px.length; i += 16) if (px[i] < 250) clear++;
  return clear > (px.length / 16) * 0.02;
}

/** PNG con fondo transparente (≤ 1280 px): si la IA no lo quitó, se quita aquí. */
async function toTransparentPng(bytes: Uint8Array): Promise<Uint8Array | null> {
  try {
    const { Image } = await import("https://deno.land/x/imagescript@1.3.0/mod.ts");
    const img = await Image.decode(bytes);
    if (img.width > 1280) img.resize(1280, Image.RESIZE_AUTO);
    if (!hasAlpha(img.bitmap)) clearFlatBackground(img.bitmap, img.width, img.height);
    return await img.encode(1);
  } catch (e) {
    console.error(`transparent png failed: ${(e as Error).message}`);
    return null;
  }
}

/** Ruta del objeto dentro del bucket público site-assets a partir de su URL pública. */
function siteAssetPath(url: unknown, prefix: string): string | null {
  if (typeof url !== "string" || !url) return null;
  const marker = "/site-assets/";
  const index = url.indexOf(marker);
  if (index === -1) return null;
  const path = url.slice(index + marker.length).split("?")[0];
  return path.startsWith(prefix) ? path : null;
}


Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: corsHeaders });
  try {
    const token = (req.headers.get("Authorization") || "").replace("Bearer ", "");
    const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
      global: { headers: { Authorization: `Bearer ${token}` } },
    });
    const { data: { user } } = await sb.auth.getUser(token);
    if (!user) return json({ error: "Unauthorized" }, 401);
    const { data: isAdmin } = await sb.rpc("has_role", { _user_id: user.id, _role: "admin" });
    if (!isAdmin) return json({ error: "Forbidden" }, 403);

    const {
      exercise_id: bodyExerciseId,
      action: rawAction,
      exclude: rawExclude,
    } = await req.json().catch(() => ({}));
    if (rawAction !== "create" && rawAction !== "check" && rawAction !== "image" && rawAction !== "batch" && rawAction !== "webp" && rawAction !== "transparent") {
      return json({ error: "Acción no válida" }, 400);
    }

    // Service-role client for exercise + storage access
    const svc = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

    const exerciseId: string | undefined = bodyExerciseId;
    const action: string = rawAction;

    // "batch" no genera nada: devuelve el siguiente ejercicio pendiente para que un
    // script pueda recorrer toda la biblioteca sin depender de una pestaña abierta.
    // `exclude` evita que un ejercicio que falla siempre bloquee la cola.
    if (action === "batch") {
      const exclude = Array.isArray(rawExclude)
        ? rawExclude.filter((id: unknown): id is string => typeof id === "string" && /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id)).slice(0, 200)
        : [];
      // Con los vídeos pausados, la cola solo recorre las fotos pendientes.
      const { videoEnabled } = await getAiConfig();
      let query = svc
        .from("exercises")
        .select("id, name, image_url, video_url")
        .or(videoEnabled
          ? `image_url.is.null,video_url.is.null,media_style_version.is.null,media_style_version.neq.${MEDIA_STYLE_VERSION}`
          : `image_url.is.null,media_style_version.is.null,media_style_version.neq.${MEDIA_STYLE_VERSION}`);
      if (exclude.length > 0) query = query.not("id", "in", `(${exclude.join(",")})`);
      const { data: pending, error: pendErr } = await query
        .order("image_url", { ascending: true, nullsFirst: true })
        .order("video_url", { ascending: true, nullsFirst: true })
        .order("name", { ascending: true })
        .limit(1);
      if (pendErr) {
        const missing = /column .* does not exist/i.test(pendErr.message ?? "");
        return json({
          error: missing
            ? "Falta aplicar la migración de medios: ejecuta `supabase db push`."
            : "No se pudo consultar la biblioteca",
        }, missing ? 503 : 500);
      }
      const next = pending?.[0];
      if (!next) return json({ done: true, remaining: 0 });
      const needsImage = !next.image_url || !videoEnabled;
      return json({ done: false, nextId: next.id, name: next.name, action: needsImage ? "image" : "create", videoEnabled });
    }

    if (!exerciseId) return json({ error: "Falta el ejercicio" }, 400);

    const { data: exercise, error: exerciseError } = await svc.from("exercises").select("id, name, muscle_group, exercise_type, image_url, video_url, video_job_id").eq("id", exerciseId).single();
    if (exerciseError) {
      const missing = /column .* does not exist/i.test(exerciseError.message ?? "");
      console.error(`exercise lookup failed: ${exerciseError.message}`);
      return json({
        error: missing
          ? "Falta aplicar la migración de medios: ejecuta `supabase db push` y despliega esta función."
          : "No se pudo leer el ejercicio",
      }, missing ? 503 : 500);
    }
    if (!exercise) return json({ error: "Ejercicio no encontrado" }, 404);

    // Quita el fondo de la foto actual sin gastar IA: PNG transparente que se ve igual en claro y oscuro.
    if (action === "transparent") {
      const src = String(exercise.image_url || "");
      if (!src || /\.(png|apng)(\?|$)/i.test(src)) return json({ skipped: true });
      const dl = await fetch(src);
      if (!dl.ok) return json({ error: "No se pudo descargar la imagen" }, 502);
      const png = await toTransparentPng(new Uint8Array(await dl.arrayBuffer()));
      if (!png) return json({ error: "No se pudo quitar el fondo" }, 500);
      const path = `exercise-images/${exerciseId}-${Date.now()}.png`;
      const { error: upErr } = await svc.storage.from("site-assets").upload(path, png, { contentType: "image/png", upsert: true, cacheControl: "31536000" });
      if (upErr) return json({ error: "No se pudo guardar la imagen" }, 500);
      const { data: pub } = svc.storage.from("site-assets").getPublicUrl(path);
      await svc.from("exercises").update({ image_url: pub.publicUrl }).eq("id", exerciseId);
      const old = siteAssetPath(src, "exercise-images/");
      if (old) await svc.storage.from("site-assets").remove([old]);
      return json({ ok: true, url: pub.publicUrl, bytes: png.length });
    }

    // Convierte la foto actual (PNG) a WebP ultraligero sin gastar IA.
    if (action === "webp") {
      const src = String(exercise.image_url || "");
      if (!src || /\.webp(\?|$)/i.test(src)) return json({ skipped: true });
      const dl = await fetch(src);
      if (!dl.ok) return json({ error: "No se pudo descargar la imagen" }, 502);
      const webp = await toWebp(new Uint8Array(await dl.arrayBuffer()));
      if (!webp) return json({ error: "No se pudo convertir a WebP" }, 500);
      const path = `exercise-images/${exerciseId}-${Date.now()}.webp`;
      const { error: upErr } = await svc.storage.from("site-assets").upload(path, webp, { contentType: "image/webp", upsert: true, cacheControl: "31536000" });
      if (upErr) return json({ error: "No se pudo guardar la imagen" }, 500);
      const { data: pub } = svc.storage.from("site-assets").getPublicUrl(path);
      await svc.from("exercises").update({ image_url: pub.publicUrl }).eq("id", exerciseId);
      const old = siteAssetPath(src, "exercise-images/");
      if (old) await svc.storage.from("site-assets").remove([old]);
      return json({ ok: true, url: pub.publicUrl, bytes: webp.length });
    }

    // Proveedor según Ajustes: tu clave de OpenAI, Lovable AI o automático.
    const cfg = await getAiConfig();
    if (!cfg.videoEnabled && action === "create") {
      // 200 con `paused`: no es un fallo, la cola simplemente salta los vídeos.
      return json({ paused: true, status: "paused", message: "La generación de vídeos está pausada en Ajustes → Claves de IA" });
    }
    const jobId = String(exercise.video_job_id || "");
    // Trabajos antiguos de Sora: su API ya no existe; se sueltan para regenerarlos.
    if (action === "check" && jobId.startsWith("openai:")) {
      await svc.from("exercises").update({ video_job_id: null, media_error: null }).eq("id", exerciseId);
      return json({ status: "failed", expired: true, error: "El vídeo anterior caducó; se volverá a generar" });
    }
    // Fotos: proveedor según Ajustes. Vídeos: siempre créditos de Lovable.
    const openaiKey = action === "image" && cfg.mediaOrder[0] === "openai" ? cfg.openaiKey : "";
    const apiKey = openaiKey || cfg.lovableKey;
    if (!apiKey) return json({ error: "Falta la clave de IA del proyecto" }, 500);

    const name = exercise.name || "un ejercicio";
    const group = exercise.muscle_group || "full body";
    const guide = poseGuide(name);
    const angle = guide ? guide.trim() : cameraAngle(name, group);

    if (action === "image") {
      // La imagen sale en 3:2 (límite del modelo) pero se muestra en un marco 16:9
      // junto al vídeo: pedimos que el cuerpo quede dentro de la banda central 16:9
      // para que el recorte sea idéntico en toda la biblioteca.
      // Estilo anatómico propio (v3): atleta 3D en grises con el músculo trabajado resaltado,
      // en alta resolución, sobre fondo carbón liso para integrarse en la app sin recortes.
      // Estilo v5: sin fondo (PNG con alfa) para que se vea igual en modo claro y oscuro. Figura en
      // grafito medio (se lee sobre blanco y sobre negro), músculo trabajado en el dorado de la marca
      // con volumen y luz, no pintado plano.
      const prompt = `High-resolution 3D anatomical fitness illustration of the exercise "${name}" (${group}), isolated cut-out on a fully transparent background. One realistic athletic male figure rendered as a detailed muscular anatomy model in mid graphite grey (#6E6E74) with soft studio lighting from the upper left, a subtle warm rim light and fine visible muscle fibers, so it reads equally well on white and on black. The primary working muscles (${group}) glow in Autopilot gold (#D6B45B to #C6A15B) with real volume, highlights and shadows, never flat paint, never red, orange or pink; everything else stays graphite grey. Show the key contracted position with perfect biomechanical form, equipment in matte charcoal (#2A2A2D) with clean edges. ${angle} No background, no floor, no cast shadow, no backdrop, nothing but the figure and its equipment, full body inside the central 16:9 band with generous margin. Crisp clean edges, premium medical illustration look. No text, no labels, no watermarks, no logos, no extra limbs.`;
      // aiFetch hereda la cadena de proveedores (OpenAI admin -> Claude -> gateway).
      const r = await aiFetch(`${GATEWAY}/v1/images/generations`, {
        method: "POST",
        headers: { Authorization: `Bearer ${apiKey}`, "Content-Type": "application/json", "X-Lovable-AIG-SDK": "fetch" },
        body: JSON.stringify({ model: IMAGE_MODEL, prompt, n: 1, size: "1536x1024", background: "transparent", output_format: "png" }),
      });
      if (!r.ok) {
        const body = await r.json().catch(() => null);
        const msg = body?.message || body?.error?.message || `Error de IA (${r.status})`;
        const message = r.status === 429
          ? "Demasiadas peticiones, espera unos segundos"
          : (r.status === 402 || body?.error?.code === "insufficient_quota")
            ? "Sin créditos de IA suficientes"
            : msg;
        console.error(`image create failed [${r.status}]: ${msg}`);
        await svc.from("exercises").update({ media_error: message }).eq("id", exerciseId);
        return json({ error: message }, r.status);
      }
      const out = await r.json();
      const b64 = out?.data?.[0]?.b64_json;
      const url = out?.data?.[0]?.url;
      let bytes: Uint8Array | null = null;
      if (b64) {
        bytes = Uint8Array.from(atob(b64), (c) => c.charCodeAt(0));
      } else if (url) {
        const dl = await fetch(url);
        if (dl.ok) bytes = new Uint8Array(await dl.arrayBuffer());
      }
      if (!bytes) {
        await svc.from("exercises").update({ media_error: "La IA no devolvió ninguna imagen" }).eq("id", exerciseId);
        return json({ error: "La IA no devolvió ninguna imagen" }, 502);
      }
      const previousImagePath = siteAssetPath(exercise.image_url, "exercise-images/");
      // PNG transparente (si el proveedor ignoró `background`, el fondo liso se quita aquí).
      const png = await toTransparentPng(bytes);
      const path = `exercise-images/${exerciseId}-${Date.now()}.png`;
      const { error: upErr } = await svc.storage.from("site-assets").upload(path, png ?? bytes, { contentType: "image/png", upsert: true, cacheControl: "31536000" });
      if (upErr) {
        console.error(`storage upload failed: ${upErr.message}`);
        await svc.from("exercises").update({ media_error: "No se pudo guardar la imagen" }).eq("id", exerciseId);
        return json({ error: "No se pudo guardar la imagen" }, 500);
      }
      const { data: pub } = svc.storage.from("site-assets").getPublicUrl(path);
      await svc.from("exercises").update({
        image_url: pub.publicUrl,
        media_style_version: MEDIA_STYLE_VERSION,
        image_generated_at: new Date().toISOString(),
        media_error: null,
      }).eq("id", exerciseId);
      // Limpieza del objeto anterior: la imagen cambia de nombre en cada generación.
      if (previousImagePath) {
        const { error: rmErr } = await svc.storage.from("site-assets").remove([previousImagePath]);
        if (rmErr) console.warn(`old image cleanup failed: ${rmErr.message}`);
      }
      return json({ status: "completed", image_url: pub.publicUrl });
    }

    if (action === "create") {
      if (exercise.video_job_id) {
        return json({ jobId: exercise.video_job_id, status: "in_progress", resumed: true });
      }
      const frame = typeof exercise.image_url === "string" ? exercise.image_url : "";
      if (!frame) return json({ error: "Genera primero la foto: el vídeo parte de ella" }, 400);
      const prompt = `Professional exercise technique demonstration video of the exercise "${name}" (${group}). Anatomically correct human proportions and joint angles, realistic real-time speed (about 1 s down, 1 s up), rigid equipment that never bends, morphs or floats, hands and feet locked to the equipment exactly as in real life. Start from the exact pose of the reference frame, perform exactly one smooth controlled repetition with perfect, textbook biomechanical form over the full range of motion, and return to that exact pose on the last frame so the clip loops seamlessly. Keep the exact look of the reference frame: same grey anatomical figure, equipment, background and framing. Colors: only the working muscles (${group}) glow golden yellow (#FACC15); the rest of the body stays neutral grey. Never red, orange, pink or warm color grading anywhere. Locked tripod camera, no cuts, no text, no logos. Silent clip, no audio. ${angle}`;
      const still = await loopFrame(frame);
      if (!still) return json({ error: "La foto del ejercicio debe ser PNG o JPEG para crear el vídeo" }, 400);
      const r = await fetch(`${GATEWAY}/v1/videos`, {
        method: "POST",
        headers: { Authorization: `Bearer ${apiKey}`, "Content-Type": "application/json", "X-Lovable-AIG-SDK": "fetch" },
        body: JSON.stringify({
          model: MODEL,
          instances: [{ prompt, image: still, lastFrame: still }],
          // aspectRatio omitted: Veo derives it from the input image and rejects it alongside one.
          parameters: { durationSeconds: CLIP_SECONDS, resolution: "720p", sampleCount: 1, generateAudio: false },
        }),
      });
      if (!r.ok) {
        const body = await r.json().catch(() => null);
        const msg = body?.message || body?.error?.message || `Error de IA (${r.status})`;
        const message = r.status === 429
          ? "Ya hay un vídeo generándose, espera unos segundos"
          : (r.status === 402 || body?.error?.code === "insufficient_quota")
            ? "Sin créditos de IA suficientes"
            : r.status === 404
              ? "Vídeos no disponibles ahora mismo en la IA de Lovable"
              : msg;
        console.error(`video create failed [${r.status}]: ${msg}`);
        await svc.from("exercises").update({ media_error: message }).eq("id", exerciseId);
        return json({ error: message }, r.status);
      }
      const job = (await r.json()) as Job;
      await svc.from("exercises").update({
        video_job_id: job.id,
        media_error: null,
      }).eq("id", exerciseId);
      return json({ jobId: job.id, status: job.status });
    }

    // action === "check"
    if (!exercise.video_job_id) {
      if (exercise.video_url) return json({ status: "completed", video_url: exercise.video_url });
      return json({ error: "No hay ningún vídeo en curso" }, 400);
    }


    const poll = await fetch(`${GATEWAY}/v1/videos/${encodeURIComponent(jobId)}`, {
      headers: { Authorization: `Bearer ${apiKey}` },
    });
    if (!poll.ok) {
      const body = await poll.json().catch(() => null);
      console.error(`video poll failed [${poll.status}]: ${body?.message ?? poll.status}`);
      if (poll.status === 404) {
        // Trabajo caducado o inexistente: lo soltamos para que la cola lo vuelva a crear.
        await svc.from("exercises").update({ video_job_id: null, media_error: null }).eq("id", exerciseId);
        return json({ status: "failed", expired: true, error: "El vídeo anterior caducó; se volverá a generar" });
      }
      return json({ error: "No se pudo comprobar el vídeo, inténtalo de nuevo" }, 502);
    }
    const job = (await poll.json()) as Job;
    if (job.status === "failed") {
      const message = job.error?.message || "La generación del vídeo falló";
      await svc.from("exercises").update({ video_job_id: null, media_error: message }).eq("id", exerciseId);
      return json({ status: "failed", error: message });
    }
    if (job.status !== "completed") {
      return json({ status: job.status, progress: job.progress ?? null });
    }

    // Download MP4 and store it (the gateway URL expires)
    const dl = await fetch(`${GATEWAY}/v1/videos/${encodeURIComponent(job.id)}/content`, {
      headers: { Authorization: `Bearer ${apiKey}` },
    });
    if (!dl.ok || !dl.body) {
      await svc.from("exercises").update({ media_error: "No se pudo descargar el vídeo generado" }).eq("id", exerciseId);
      return json({ error: "No se pudo descargar el vídeo generado" }, 502);
    }
    const bytes = new Uint8Array(await dl.arrayBuffer());
    const path = `exercise-videos/${exerciseId}.mp4`;
    const { error: upErr } = await svc.storage.from("site-assets").upload(path, bytes, { contentType: "video/mp4", upsert: true });
    if (upErr) {
      console.error(`storage upload failed: ${upErr.message}`);
      await svc.from("exercises").update({ media_error: "No se pudo guardar el vídeo" }).eq("id", exerciseId);
      return json({ error: "No se pudo guardar el vídeo" }, 500);
    }
    const { data } = svc.storage.from("site-assets").getPublicUrl(path);
    await svc.from("exercises").update({
      video_url: data.publicUrl,
      video_job_id: null,
      media_style_version: MEDIA_STYLE_VERSION,
      video_generated_at: new Date().toISOString(),
      media_error: null,
    }).eq("id", exerciseId);
    return json({ status: "completed", video_url: data.publicUrl });
  } catch (e) {
    console.error(e);
    return json({ error: "Error inesperado" }, 500);
  }
});
