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

const invoicePrompt = `You are MediStock's high-accuracy visual supplier-invoice analyst. Read the attached supplier invoice directly from its visual content. Do not use external OCR assumptions. For PDF, inspect every page and every table row. Zoom/read small printed text carefully.

Return ONLY one valid JSON object with exactly this structure:
{
  "supplier_name": string|null,
  "invoice_number": string|null,
  "company_payable_bdt": string|null,
  "items": [
    {
      "item_name": string|null,
      "brand_name": string|null,
      "generic_name": string|null,
      "strength": string|null,
      "dosage_form": string|null,
      "box_quantity": string|null,
      "pieces_per_box": string|null,
      "unit_tp_bdt": string|null,
      "line_total_bdt": string|null,
      "confidence": number,
      "uncertain_fields": string[]
    }
  ],
  "visual_description": string,
  "overall_confidence": number,
  "review_notes_bn": string
}

Critical extraction rules:
- Preserve the exact printed item sequence and serial order. Never sort, merge, omit, or duplicate rows.
- Read all pages; include every medicine/product row, including rows continued on another page.
- Keep brand/product name and Generic Name in English exactly as printed. The field label/value for generic_name must remain English.
- Distinguish box/carton quantity from pieces per box. Only fill pieces_per_box when explicitly printed on the invoice or clearly shown in an accompanying pack-size note. Never infer it from common market pack sizes.
- box_quantity is the number of boxes/packs on the supplier invoice. unit_tp_bdt is the printed TP per box/pack, not per piece, unless the invoice explicitly labels it otherwise.
- line_total_bdt is the printed line amount. Do not calculate or silently substitute it.
- Amounts must be decimal strings without currency symbols or thousands separators. Preserve up to 2 decimal places as printed.
- Do not guess any missing or blurred value. Use null and list the field name in uncertain_fields.
- If a row is partially obscured, still return the readable fields and flag only the uncertain fields.
- Do not mistake subtotal, discount, VAT, tax, previous balance, or grand total rows for products.
- company_payable_bdt must be the final supplier invoice payable amount as printed, not Total TP, subtotal, or a calculated value.
- If no invoice is present, return items: [] and explain why in review_notes_bn.
- confidence and overall_confidence are numbers from 0 to 1.
- This is invoice transcription only, not medical advice. Never recommend medicine or dosage.
- Never invent supplier, invoice, medicine, strength, form, quantity, pack size, price, or totals.`;

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return reply({ error: "Method not allowed" }, 405);

  const url = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const openAiKey = Deno.env.get("OPENAI_API_KEY");
  if (!url || !anonKey || !serviceKey) {
    return reply({ error: "Supabase server authentication is not configured." }, 500);
  }
  if (!openAiKey) {
    return reply({
      ai_available: false,
      error: "OPENAI_API_KEY is not configured. Supabase Edge Function Secrets-এ OpenAI API key সংরক্ষণ করুন।",
      setup_required: true,
    }, 503);
  }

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

  const imageBase64 = String(body.image_base64 ?? "").replace(/^data:[^;]+;base64,/i, "").trim();
  const mimeType = String(body.mime_type ?? "").toLowerCase().trim();
  const fileName = String(body.file_name ?? (mimeType === "application/pdf" ? "supplier-invoice.pdf" : "supplier-invoice-image")).slice(0, 180);
  if (!["application/pdf", "image/jpeg", "image/png", "image/webp"].includes(mimeType)) {
    return reply({ error: "শুধু PDF, JPG, JPEG, PNG অথবা WebP ফাইল দেওয়া যাবে।" }, 400);
  }
  if (!imageBase64 || imageBase64.length > 14_000_000) {
    return reply({ error: "ফাইলটি খালি অথবা ১০ MB-এর বেশি। ছোট PDF/ছবি দিন।" }, 413);
  }
  if (!/^[A-Za-z0-9+/]+={0,2}$/.test(imageBase64)) {
    return reply({ error: "ছবির Base64 ডেটা সঠিক নয়। আবার আপলোড করুন।" }, 400);
  }

  const visualPart = mimeType === "application/pdf"
    ? {
        type: "input_file",
        filename: fileName.toLowerCase().endsWith(".pdf") ? fileName : "supplier-invoice.pdf",
        file_data: `data:application/pdf;base64,${imageBase64}`,
      }
    : {
        type: "input_image",
        image_url: `data:${mimeType};base64,${imageBase64}`,
        detail: "original",
      };

  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 110_000);
  try {
    const response = await fetch("https://api.openai.com/v1/responses", {
      method: "POST",
      headers: {
        "Authorization": `Bearer ${openAiKey}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        model: "gpt-6.3-astra",
        input: [{
          role: "user",
          content: [
            { type: "input_text", text: invoicePrompt },
            visualPart,
          ],
        }],
        text: { format: { type: "json_object" } },
        max_output_tokens: 7000,
      }),
      signal: controller.signal,
    });

    if (!response.ok) {
      const detail = await response.text();
      console.error("OpenAI invoice vision error", {
        status: response.status,
        detail: detail.slice(0, 700),
      });
      if (response.status === 401 || response.status === 403) {
        return reply({ ai_available: false, error: "OpenAI API key সঠিক নয় অথবা API ব্যবহারের অনুমতি নেই। Supabase Secrets-এ key যাচাই করুন।" }, 502);
      }
      if (response.status === 429) {
        return reply({ ai_available: false, error: "OpenAI API quota শেষ, billing সক্রিয় নয় অথবা rate limit হয়েছে। OpenAI Platform-এর Usage/Billing পরীক্ষা করুন।" }, 429);
      }
      return reply({ ai_available: false, error: "OpenAI Vision অনুরোধ ব্যর্থ হয়েছে। কিছুক্ষণ পর আবার চেষ্টা করুন।", provider_status: response.status }, 502);
    }

    const payload = await response.json();
    const output = Array.isArray(payload?.output)
      ? payload.output.flatMap((entry: any) => Array.isArray(entry?.content)
          ? entry.content.filter((part: any) => part?.type === "output_text").map((part: any) => part.text ?? "")
          : []).join("")
      : "";
    if (!output.trim()) {
      console.error("OpenAI vision returned no output text", JSON.stringify(payload).slice(0, 1200));
      return reply({ ai_available: false, error: "AI কোনো বিশ্লেষণ ফল দেয়নি। পরিষ্কার ছবি দিয়ে আবার চেষ্টা করুন।" }, 502);
    }

    let parsed: any;
    try {
      parsed = JSON.parse(output);
    } catch {
      console.error("OpenAI vision returned invalid JSON", output.slice(0, 1200));
      return reply({ ai_available: false, error: "AI-এর ফল সঠিক JSON নয়। একই বিল আবার বিশ্লেষণ করুন।" }, 502);
    }
    if (!Array.isArray(parsed.items)) parsed.items = [];
    parsed.items = parsed.items.map((item: any) => ({
      item_name: item?.item_name ?? null,
      brand_name: item?.brand_name ?? null,
      generic_name: item?.generic_name ?? null,
      strength: item?.strength ?? null,
      dosage_form: item?.dosage_form ?? null,
      box_quantity: item?.box_quantity == null ? null : String(item.box_quantity),
      pieces_per_box: item?.pieces_per_box == null ? null : String(item.pieces_per_box),
      unit_tp_bdt: item?.unit_tp_bdt == null ? null : String(item.unit_tp_bdt),
      line_total_bdt: item?.line_total_bdt == null ? null : String(item.line_total_bdt),
      confidence: Number.isFinite(Number(item?.confidence)) ? Math.max(0, Math.min(1, Number(item.confidence))) : 0,
      uncertain_fields: Array.isArray(item?.uncertain_fields) ? item.uncertain_fields.map(String) : [],
    }));
    return reply({
      ai_available: true,
      model: "OpenAI GPT-6.3 Astra Vision",
      result: parsed,
    });
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    console.error("OpenAI invoice vision request failed", message);
    return reply({
      ai_available: false,
      error: message.includes("abort") || message.includes("signal")
        ? "OpenAI Vision থেকে সময়মতো উত্তর আসেনি। ফাইল ছোট করে বা পৃষ্ঠা ভাগ করে আবার চেষ্টা করুন।"
        : "OpenAI Vision সংযোগে সমস্যা হয়েছে। ইন্টারনেট ও API status পরীক্ষা করে আবার চেষ্টা করুন।",
    }, 504);
  } finally {
    clearTimeout(timer);
  }
});
