import { errorMessage } from "../_shared/runtime-values.ts";
import { serve } from "https://deno.land/std@0.190.0/http/server.ts";
import Stripe from "https://esm.sh/stripe@18.5.0";
import { createClient } from "npm:@supabase/supabase-js@2.57.2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-supabase-client-platform, x-supabase-client-platform-version, x-supabase-client-runtime, x-supabase-client-runtime-version",
};

const log = (step: string, details?: unknown) => {
  console.log(`[CREATE-CHECKOUT] ${step}`, details ? JSON.stringify(details) : "");
};

/**
 * Debe coincidir con `DASHBOARD_CHAT_ENABLED` de `src/shared/lib/releaseScope.ts`.
 * El edge function no importa código del cliente, así que la constante se replica
 * aquí: mientras el chat de cliente esté apagado no se vende un plan con entrenador
 * que promete chat/videollamada.
 */
const CHAT_ENABLED = false;

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { headers: corsHeaders });
  }

  const supabaseClient = createClient(
    Deno.env.get("SUPABASE_URL") ?? "",
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    { auth: { persistSession: false } }
  );

  try {
    log("Started");

    const authHeader = req.headers.get("Authorization");
    if (!authHeader) return new Response(JSON.stringify({ error: "No autenticado" }), { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } });
    const token = authHeader.replace("Bearer ", "");
    const { data: userData, error: userError } = await supabaseClient.auth.getUser(token);
    if (userError) throw new Error(`Auth error: ${userError.message}`);
    const user = userData.user;
    if (!user?.email) throw new Error("User not authenticated");
    log("User authenticated", { userId: user.id });

    // Plus (training) es el plan por defecto: es el que se vende primero. Coach solo
    // si el usuario lo pide explícitamente.
    let plan: "training" | "full" | "transform" = "training";
    let instant = false;
    try {
      const body = await req.json();
      instant = body.instant === true;
      const p = String(body.plan || "").toLowerCase().trim();
      if (p === "training" || p === "plus") plan = "training";
      else if (p === "transform") plan = "transform";
      else if (p === "full" || p === "coach" || p === "completo") plan = "full";
      else if (p) {
        return new Response(
          JSON.stringify({ error: `Plan no reconocido: "${p}"`, code: "unknown_plan" }),
          { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } },
        );
      }
    } catch { /* sin cuerpo: se usa el plan por defecto */ }
    log("Request params", { plan });

    if (!CHAT_ENABLED && (plan === "full" || plan === "transform")) {
      log("Coach plan blocked: chat disabled", { plan });
      return new Response(
        JSON.stringify({ code: "chat_not_available", error: "El plan con entrenador no está disponible todavía." }),
        { status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" } },
      );
    }

    // Read all settings from DB
    const { data: settings } = await supabaseClient
      .from("settings")
      .select("*")
      .limit(1)
      .single();

    if (settings?.free_campaign) return new Response(JSON.stringify({ code: "free_campaign", error: "Las compras de planes están desactivadas durante la campaña gratuita." }), { status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" } });
    const paymentMode = (settings?.payment_mode || "test") as "test" | "live";

    // App en desarrollo con el pago en modo prueba: Plus al momento y sin pasarela, siete días como la prueba de verdad.
    // No abre nada nuevo (en ese modo la tarjeta de prueba ya lo daba gratis) y con el pago real se niega siempre.
    if (instant) {
      if (settings?.payment_mode !== "test" || plan !== "training") {
        return new Response(JSON.stringify({ code: "not_test_mode", error: "Solo funciona con el pago en modo prueba (Admin → Pagos)." }), {
          status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      const until = new Date(Date.now() + 7 * 86_400_000).toISOString();
      const { error: profileError } = await supabaseClient.from("profiles").update({
        payment_status: "paid", subscription_tier: "training", subscription_status: "trialing", subscription_end: until,
      }).eq("user_id", user.id);
      if (profileError) throw profileError;
      const { error: entitlementError } = await supabaseClient.from("entitlements").upsert({
        user_id: user.id, plan: "plus", source: "manual", status: "trialing", expires_at: until,
      }, { onConflict: "user_id,plan,source" });
      if (entitlementError) throw entitlementError;
      log("Test Plus activated", { userId: user.id });
      return new Response(JSON.stringify({ activated: true, ends_at: until }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
    }

    const s: Record<string, unknown> = settings || {};
    const linkKey = `payment_link_${plan}_${paymentMode}`;
    const PAYMENT_LINK = typeof s[linkKey] === "string" ? s[linkKey] : "";
    log("Payment link lookup", { plan, paymentMode, hasLink: Boolean(PAYMENT_LINK) });

    if (!PAYMENT_LINK) {
      // Error de configuración, no del usuario: se devuelve en claro para poder
      // mostrar un mensaje accionable en vez de un 500 genérico.
      log("Payment link missing", { linkKey });
      return new Response(
        JSON.stringify({
          error: `Payment link no configurado para el plan "${plan}" en modo ${paymentMode}. Configúralo en Admin → Pagos.`,
          code: "no_price",
        }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } },
      );
    }

    // A checkout attempt does not grant access; only verified Stripe events do.

    // Append client_reference_id para que Stripe webhook pueda mapear al usuario
    const sep = PAYMENT_LINK.includes("?") ? "&" : "?";
    const finalUrl = `${PAYMENT_LINK}${sep}client_reference_id=${user.id}&prefilled_email=${encodeURIComponent(user.email)}`;

    return new Response(JSON.stringify({ url: finalUrl, fallback: "payment_link" }), {
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (error) {
    log("ERROR", { message: errorMessage(error), stack: error instanceof Error ? error.stack : undefined });
    return new Response(JSON.stringify({ error: errorMessage(error) }), {
      headers: { ...corsHeaders, "Content-Type": "application/json" },
      status: 500,
    });
  }
});
