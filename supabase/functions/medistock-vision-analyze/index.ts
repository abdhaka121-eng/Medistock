import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const reply = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return reply({ error: "Method not allowed" }, 405);

  const url = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const geminiKey = Deno.env.get("GEMINI_API_KEY");
  if (!url || !anonKey || !serviceKey) return reply({ error: "Server authentication is not configured." }, 500);
  if (!geminiKey) return reply({ ai_available: false, error: "GEMINI_API_KEY secret is not configured." }, 503);

  const authHeader = req.headers.get("Authorization") ?? "";
  if (!authHeader.startsWith("Bearer ")) return reply({ error: "Unauthorized" }, 401);

  const caller = createClient(url, anonKey, {
    global: { headers: { Authorization: authHeader } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const admin = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: authData, error: authError } = await caller.auth.getUser();
  if (authError || !authData.user) return reply({ error: "Invalid session" }, 401);

  const { data: profile, error: profileError } = await admin
    .from("profiles").select("role, is_active").eq("id", authData.user.id).maybeSingle();
  if (profileError || profile?.is_active !== true ||
      !["admin", "super_admin"].includes(String(profile?.role ?? "").toLowerCase())) {
    return reply({ error: "Only an active admin can use AI invoice analysis." }, 403);
  }

  let body: Record<string, unknown>;
  try { body = await req.json(); } catch { return reply({ error: "Invalid JSON body." }, 400); }
  const imageBase64 = String(body.image_base64 ?? "");
  const mimeType = String(body.mime_type ?? "").toLowerCase();
  if (!["application/pdf", "image/jpeg", "image/png", "image/webp"].includes(mimeType)) {
    return reply({ error: "শুধু PDF, JPG, PNG অথবা WebP ফাইল দেওয়া যাবে।" }, 400);
  }
  if (!imageBase64 || imageBase64.length > 14_000_000) {
    return reply({ error: "ছবিটি খালি অথবা ১০ MB-এর বেশি। ছোট ছবি দিন।" }, 413);
  }

  const prompt = `You are MediStock's visual document and medicine-pack recognition assistant. Inspect the supplied image or PDF directly using vision; inspect all PDF pages and do not rely on OCR-only assumptions.
Return ONLY valid JSON with this exact shape:
{
 "supplier_name": string|null,
 "invoice_number": string|null,
 "company_payable_bdt": string|null,
 "items": [
  {"item_name": string|null, "brand_name": string|null, "generic_name": string|null,
   "strength": string|null, "dosage_form": string|null, "box_quantity": string|null,
   "pieces_per_box": string|null, "unit_tp_bdt": string|null, "line_total_bdt": string|null,
   "confidence": number, "uncertain_fields": string[]}
 ],
 "visual_description": string,
 "overall_confidence": number,
 "review_notes_bn": string
}
Rules:
- Preserve the invoice's printed item order and serial order exactly.
- Copy visible values faithfully. Do not calculate or guess missing values.
- If a field is unreadable or ambiguous, use null and name it in uncertain_fields.
- Keep brand and generic names in English as printed; Generic Name is always an English field/value.
- Distinguish box quantity from pieces per box. Never infer pieces per box from a brand or common pack size.
- Amounts must be decimal strings as printed, without currency symbols or thousands separators.
- This is visual extraction only, not medical advice. Never recommend medicine or dosage.
- Do not invent supplier, medicine, strength, dosage form, quantity, price or invoice details.
- If the image is a medicine package rather than an invoice, identify only clearly visible package text in the item fields and describe the package in visual_description.
- All uncertain information must be explicitly flagged for human review.`;

  const response = await fetch(
    "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.8-flash:generateContent?key=" + encodeURIComponent(geminiKey),
    {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        contents: [{ role: "user", parts: [
          { text: prompt },
          { inline_data: { mime_type: mimeType, data: imageBase64 } },
        ] }],
        generationConfig: { responseMimeType: "application/json", temperature: 0.1, maxOutputTokens: 5000 },
      }),
    },
  );
  if (!response.ok) {
    const detail = await response.text();
    console.error("Gemini vision error", response.status, detail.slice(0, 500));
    return reply({ ai_available: false, error: "AI vision service temporarily unavailable." }, 502);
  }
  const payload = await response.json();
  const output = payload?.candidates?.[0]?.content?.parts?.map((part: { text?: string }) => part.text ?? "").join("") ?? "";
  try {
    const parsed = JSON.parse(output);
    if (!Array.isArray(parsed.items)) parsed.items = [];
    return reply({ ai_available: true, model: "Gemini 3.8 Flash Vision", result: parsed });
  } catch {
    console.error("Gemini vision returned invalid JSON", output.slice(0, 500));
    return reply({ ai_available: false, error: "AI returned an unreadable result. Please retry with a clearer image." }, 502);
  }
});
