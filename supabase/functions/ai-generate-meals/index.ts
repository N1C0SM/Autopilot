import { errorMessage } from "../_shared/runtime-values.ts";
import { aiFetch } from "../_shared/ai-provider.ts";
import { realAllergies } from "../_shared/nutrition.ts";
import { hasNutrition } from "../_shared/entitlements.ts";
const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.95.0";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: corsHeaders });
  try {
    // Allow authenticated users OR internal service-role callers (generate-plan).
    const token = (req.headers.get("Authorization") || "").replace("Bearer ", "");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") || "";
    let authorized = false;
    if (token && serviceKey && token === serviceKey) {
      authorized = true;
    } else if (token) {
      const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!);
      const { data: { user } } = await sb.auth.getUser(token);
      if (user) {
        const admin = createClient(Deno.env.get("SUPABASE_URL")!, serviceKey);
        const { data: profile } = await admin.from("profiles")
          .select("payment_status, subscription_tier, subscription_status, subscription_end, stripe_payment_id")
          .eq("user_id", user.id).single();
        const { data: isAdmin } = await admin.rpc("has_role", { _user_id: user.id, _role: "admin" });
        const { data: isTrainer } = await admin.rpc("has_role", { _user_id: user.id, _role: "trainer" });
        // Same campaign flag generate-plan uses, so a free-campaign user is not
        // denied here after being granted nutrition there.
        const { data: freeCampaign } = await admin.rpc("get_free_campaign");
        authorized = hasNutrition(profile, Date.now(), freeCampaign === true) || !!isAdmin || !!isTrainer;
      }
    }
    if (!authorized) {
      return new Response(JSON.stringify({ error: "Unauthorized" }), { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } });
    }

    const { preferences, allergies, goal, macros, weight } = await req.json();
    const LOVABLE_API_KEY = Deno.env.get("LOVABLE_API_KEY");
    if (!LOVABLE_API_KEY) throw new Error("LOVABLE_API_KEY missing");

    const totalKcal = (macros?.protein || 0) * 4 + (macros?.carbs || 0) * 4 + (macros?.fats || 0) * 9;

    // «3 comidas al día» sale de sus respuestas; sin ellas, cuatro.
    const count = Math.min(6, Math.max(2, Number(/(\d+) comidas al día/.exec(preferences || "")?.[1]) || 4));
    const names = ({ 2: "Comida y Cena", 3: "Desayuno, Comida y Cena", 4: "Desayuno, Comida, Merienda y Cena",
      5: "Desayuno, Media mañana, Comida, Merienda y Cena" } as Record<number, string>)[count] ?? "los momentos del día";
    // Lista cerrada: lo que no está en «Le gusta: …» es que no le gusta.
    const likes = /Le gusta: ([^·]+)/.exec(preferences || "")?.[1]?.trim();

    const sys = `Eres un nutricionista deportivo. Diseñas planes de comidas SOLO con los alimentos que el usuario ha elegido, evitando estrictamente sus alergias. Cuadras macros y calorías diarias para que cumpla su objetivo. Devuelves exactamente ${count} comidas (${names}). Responde SIEMPRE llamando a generate_meal_plan.`;

    const userMsg = `Objetivo: ${goal}
Peso: ${weight}kg
Macros diarios objetivo: P=${macros?.protein}g, C=${macros?.carbs}g, F=${macros?.fats}g (~${totalKcal} kcal)
${likes ? `Alimentos permitidos (lista cerrada): ${likes}` : "Alimentos permitidos: sin preferencias específicas"}
Otros datos: ${(preferences || "").replace(/ ?·? ?Le gusta: [^·]+/, "") || "ninguno"}
Alergias / intolerancias: ${realAllergies(allergies, preferences) || "ninguna"}
${likes ? `
REGLA PRINCIPAL: usa únicamente alimentos de la lista cerrada. Una categoría permite sus tipos («Verduras»: brócoli, calabacín…; «Pescado»: merluza, salmón…). Todo lo que no esté en la lista NO le gusta y no puede aparecer, ni como guarnición. Solo se añaden sin estar: agua, sal, especias, hierbas, ajo, limón, vinagre y aceite de oliva. Si con la lista no se llega a un macro, acércate todo lo posible sin salirte de ella. Las alergias mandan sobre la lista.
` : ""}
Diseña un plan de comidas REAL, sabroso y realista. El usuario pesa la comida con báscula: desglosa cada comida en sus ingredientes con el peso exacto en gramos (ml para líquidos), indicando si es en crudo o cocido cuando cambie el peso (p. ej. «Arroz basmati, en crudo»: 80 g). Nada de medidas caseras. La descripción es solo el nombre corto del plato, sin cantidades. Da los gramos de proteína, carbohidratos y grasas de cada comida calculados con esos pesos: la suma de todas las comidas debe acercarse lo máximo posible a los macros diarios objetivo. NO uses ningún alimento que el usuario haya marcado como alergia.`;

    const resp = await aiFetch("https://ai.gateway.lovable.dev/v1/chat/completions", {
      method: "POST",
      headers: { Authorization: `Bearer ${LOVABLE_API_KEY}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        model: "google/gemini-2.5-flash",
        messages: [
          { role: "system", content: sys },
          { role: "user", content: userMsg },
        ],
        tools: [{
          type: "function",
          function: {
            name: "generate_meal_plan",
            description: "Devuelve el plan de comidas personalizado",
            parameters: {
              type: "object",
              properties: {
                meals: {
                  type: "array",
                  description: `Lista de ${count} comidas`,
                  items: {
                    type: "object",
                    properties: {
                      name: { type: "string", description: "Nombre del momento de la comida (Desayuno, Almuerzo, etc.)" },
                      description: { type: "string", description: "Nombre corto del plato, sin cantidades" },
                      ingredients: {
                        type: "array",
                        description: "Ingredientes con su peso para pesarlos en báscula",
                        items: {
                          type: "object",
                          properties: {
                            food: { type: "string", description: "Alimento y su estado si cambia el peso (en crudo, cocido, escurrido)" },
                            grams: { type: "number", description: "Cantidad exacta" },
                            unit: { type: "string", enum: ["g", "ml"], description: "g, o ml para líquidos" },
                          },
                          required: ["food", "grams", "unit"],
                        },
                      },
                      protein: { type: "number", description: "Gramos de proteína de esta comida" },
                      carbs: { type: "number", description: "Gramos de carbohidratos de esta comida" },
                      fats: { type: "number", description: "Gramos de grasas de esta comida" },
                    },
                    required: ["name", "description", "ingredients", "protein", "carbs", "fats"],
                  },
                },
              },
              required: ["meals"],
            },
          },
        }],
        tool_choice: { type: "function", function: { name: "generate_meal_plan" } },
      }),
    });

    if (!resp.ok) {
      const text = await resp.text();
      console.error("[ai-generate-meals] AI error", resp.status, text);
      // Keep credit/quota/policy statuses so callers can show a clear message instead of a 500.
      if ([402, 403, 429].includes(resp.status)) {
        const error = resp.status === 429
          ? "La IA está saturada ahora mismo. Inténtalo de nuevo en unos minutos."
          : resp.status === 402 ? "Sin créditos de IA suficientes para generar el menú." : "La IA no está disponible ahora mismo.";
        return new Response(JSON.stringify({ error, code: resp.status }), {
          status: resp.status, headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      throw new Error(`AI error ${resp.status}`);
    }
    const json = await resp.json();
    const args = json.choices?.[0]?.message?.tool_calls?.[0]?.function?.arguments;
    if (!args) throw new Error("No tool call returned");
    const parsed = JSON.parse(args);
    return new Response(JSON.stringify({ meals: parsed.meals || [] }), {
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (e: unknown) {
    console.error("[ai-generate-meals] ERROR:", errorMessage(e));
    return new Response(JSON.stringify({ error: errorMessage(e) }), {
      status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
