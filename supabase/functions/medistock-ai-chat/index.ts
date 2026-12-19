import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const reply = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { ...corsHeaders, "Content-Type": "application/json" },
});

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return reply({ error: "Method not allowed" }, 405);
  const url = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const geminiKey = Deno.env.get("GEMINI_API_KEY");
  if (!url || !anonKey || !serviceKey) return reply({ error: "Server authentication is not configured." }, 500);
  if (!geminiKey) return reply({ error: "GEMINI_API_KEY secret is not configured." }, 503);

  const authHeader = req.headers.get("Authorization") ?? "";
  if (!authHeader.startsWith("Bearer ")) return reply({ error: "Unauthorized" }, 401);
  const caller = createClient(url, anonKey, {
    global: { headers: { Authorization: authHeader } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data: authData, error: authError } = await caller.auth.getUser();
  if (authError || !authData.user) return reply({ error: "Invalid session" }, 401);
  const { data: profile, error: profileError } = await admin.from("profiles")
    .select("role, is_active").eq("id", authData.user.id).maybeSingle();
  if (profileError || profile?.is_active !== true ||
      !["admin", "super_admin"].includes(String(profile?.role ?? "").toLowerCase())) {
    return reply({ error: "শুধু সক্রিয় Admin এই AI Chat ব্যবহার করতে পারবেন।" }, 403);
  }

  let body: Record<string, unknown>;
  try { body = await req.json(); } catch { return reply({ error: "Invalid JSON body." }, 400); }
  const rawMessages = Array.isArray(body.messages) ? body.messages : [];
  const messages = rawMessages.slice(-12).flatMap((m: any) => {
    if (!m || !["user", "assistant"].includes(m.role) || typeof m.text !== "string") return [];
    const text = m.text.trim().slice(0, 4000);
    return text ? [{ role: m.role === "assistant" ? "model" : "user", parts: [{ text }] }] : [];
  });
  if (!messages.length || messages[messages.length - 1].role !== "user") return reply({ error: "একটি প্রশ্ন লিখুন।" }, 400);

  const systemInstruction = "আপনি MediStock-এর বাংলা AI সহকারী। সব উত্তর সহজ ও পরিষ্কার বাংলায় দিন। MediStock-এর Admin Panel, medicine master, stock, supplier invoice, purchase, sales, reports এবং সফটওয়্যার ব্যবহারে সহায়তা করুন। বাস্তব ডেটাবেসে প্রবেশ বা কোনো পরিবর্তন করার ক্ষমতা আপনার নেই—এমন দাবি করবেন না। ওষুধ বিষয়ে সাধারণ শিক্ষামূলক তথ্য দিন; রোগ নির্ণয়, প্রেসক্রিপশন বা ব্যক্তিগত ডোজ নির্ধারণ করবেন না। অনিশ্চিত তথ্য বানাবেন না এবং প্রয়োজনে চিকিৎসক/ফার্মাসিস্টের পরামর্শ নিতে বলুন।";
  try {
    const response = await fetch(
      "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.8-flash:generateContent?key=" + encodeURIComponent(geminiKey),
      {
        method: "POST", headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          systemInstruction: { parts: [{ text: systemInstruction }] },
          contents: messages,
          generationConfig: { temperature: 0.4, maxOutputTokens: 1800 },
        }),
      },
    );
    if (!response.ok) {
      const detail = await response.text();
      console.error("Gemini chat error", response.status, detail.slice(0, 400));
      return reply({ error: "AI Chat service এখন ব্যস্ত। পরে আবার চেষ্টা করুন।" }, 502);
    }
    const payload = await response.json();
    const output = payload?.candidates?.[0]?.content?.parts?.map((p: { text?: string }) => p.text ?? "").join("").trim() ?? "";
    if (!output) return reply({ error: "AI কোনো উত্তর দেয়নি। আবার চেষ্টা করুন।" }, 502);
    return reply({ reply: output });
  } catch (error) {
    console.error("AI chat request failed", error);
    return reply({ error: "AI Chat সংযোগে সমস্যা হয়েছে।" }, 502);
  }
});
