import "jsr:@supabase/functions-js/edge-runtime.d.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function reply(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return reply({ error: "Method not allowed" }, 405);

  try {
    const body = await req.json();
    const query = String(body?.query ?? "").trim().slice(0, 160);
    if (query.length < 2) return reply({ error: "কমপক্ষে ২টি অক্ষর লিখুন।" }, 400);

    const apiKey = Deno.env.get("GEMINI_API_KEY");
    if (!apiKey) {
      return reply({
        ai_available: false,
        error: "GEMINI_API_KEY secret is not configured",
        search_terms: [query],
      }, 503);
    }

    const prompt = `You are MediStock Bangladesh's public medicine-catalogue search assistant.
The user typed: "${query}"
Your job is ONLY to understand the medicine catalogue search intent and produce useful search terms.
Do not diagnose, prescribe, recommend treatment, infer a disease, or suggest a dose.
Do not invent a brand, generic, strength, manufacturer, or medicine fact.
If the query is a known brand or generic, you may include its known spelling variants as search terms, but only when confident.
If uncertain, return only the original query.
Return ONLY valid JSON with this schema:
{"search_terms":["..."],"intent":"brand|generic|company|medicine_info|unknown","confidence":0.0,"note":"short Bengali note"}
Keep at most 5 short search terms. Preserve English medicine names in English. Confidence must be between 0 and 1.`;

    const response = await fetch(
      "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.8-flash:generateContent?key=" + encodeURIComponent(apiKey),
      {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          contents: [{ role: "user", parts: [{ text: prompt }] }],
          generationConfig: {
            responseMimeType: "application/json",
            temperature: 0.1,
            maxOutputTokens: 300,
          },
        }),
      },
    );

    if (!response.ok) {
      const detail = await response.text();
      console.error("Gemini API error", response.status, detail.slice(0, 500));
      return reply({ ai_available: false, search_terms: [query], error: "AI service temporarily unavailable" }, 502);
    }

    const payload = await response.json();
    const text = payload?.candidates?.[0]?.content?.parts?.map((part: { text?: string }) => part.text ?? "").join("") ?? "";
    let parsed: Record<string, unknown>;
    try {
      parsed = JSON.parse(text);
    } catch {
      return reply({ ai_available: false, search_terms: [query], error: "AI returned an unreadable response" }, 502);
    }

    const rawTerms = Array.isArray(parsed.search_terms) ? parsed.search_terms : [];
    const terms = [...new Set([query, ...rawTerms
      .filter((term): term is string => typeof term === "string")
      .map((term) => term.trim().slice(0, 100))
      .filter(Boolean)])].slice(0, 5);

    return reply({
      ai_available: true,
      search_terms: terms,
      intent: String(parsed.intent ?? "unknown"),
      confidence: Math.max(0, Math.min(1, Number(parsed.confidence ?? 0))),
      note: String(parsed.note ?? ""),
      model: "Gemini 3.8 Flash",
    });
  } catch (error) {
    console.error("public-medicine-ai-search error", error);
    return reply({ error: "অনুসন্ধান সম্পন্ন করা যায়নি।", ai_available: false }, 500);
  }
});
