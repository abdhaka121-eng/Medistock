import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });

function normalizePhone(value: string): string {
  let phone = value.trim().replace(/[\s()-]/g, "");
  if (phone.startsWith("01") && phone.length === 11) phone = "+88" + phone;
  else if (phone.startsWith("8801")) phone = "+" + phone;
  if (!/^\+8801[0-9]{9}$/.test(phone)) {
    throw new Error("সঠিক বাংলাদেশি মোবাইল নম্বর দিন।");
  }
  return phone;
}

function phoneVariants(phone: string): string[] {
  const local = "0" + phone.slice(4);
  return [...new Set([phone, phone.slice(1), local])];
}

async function sha256(value: string): Promise<string> {
  const bytes = new TextEncoder().encode(value);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

function internalEmail(phone: string): string {
  return "u" + phone.replace(/\D/g, "") + "@login.medistock.app";
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const url = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !anonKey || !serviceKey) {
    return json({ error: "সার্ভারের Authentication সেটিংস সম্পূর্ণ নয়।" }, 500);
  }

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ error: "অনুরোধটি সঠিক নয়।" }, 400);
  }

  let phone: string;
  try {
    phone = normalizePhone(String(body.phone ?? ""));
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : "সঠিক মোবাইল নম্বর দিন।" }, 400);
  }

  const password = String(body.password ?? "");
  if (!password || password.length > 128) {
    return json({ error: "মোবাইল নম্বর বা পাসওয়ার্ড সঠিক নয়।" }, 401);
  }

  const admin = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const authClient = createClient(url, anonKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  try {
    const rateKey = await sha256(phone);
    const { data: allowed, error: rateError } = await admin.rpc(
      "consume_mobile_login_attempt",
      { p_phone_hash: rateKey },
    );
    if (rateError) {
      return json({ error: "লগইন নিরাপত্তা যাচাই করা যাচ্ছে না।" }, 500);
    }
    if (allowed !== true) {
      return json({ error: "অনেকবার ভুল চেষ্টা হয়েছে। ১৫ মিনিট পরে আবার চেষ্টা করুন।" }, 429);
    }

    const { data: profile, error: profileError } = await admin
      .from("profiles")
      .select("id, phone, role, is_active")
      .in("phone", phoneVariants(phone))
      .maybeSingle();

    if (profileError || !profile || profile.is_active !== true ||
        String(profile.role ?? "").toLowerCase() !== "admin") {
      return json({ error: "মোবাইল নম্বর বা পাসওয়ার্ড সঠিক নয় অথবা অ্যাকাউন্ট নিষ্ক্রিয়।" }, 401);
    }

    const { data: userResult, error: userError } =
      await admin.auth.admin.getUserById(profile.id);
    if (userError || !userResult.user) {
      return json({ error: "ব্যবহারকারীর Authentication অ্যাকাউন্ট পাওয়া যায়নি।" }, 401);
    }

    let email = userResult.user.email;
    if (!email) {
      email = internalEmail(phone);
      const { error: migrateError } = await admin.auth.admin.updateUserById(
        profile.id,
        { email, email_confirm: true },
      );
      if (migrateError) {
        return json({ error: "পুরোনো অ্যাকাউন্ট প্রস্তুত করা যায়নি: " + migrateError.message }, 500);
      }
    }

    const { data: signedIn, error: signInError } =
      await authClient.auth.signInWithPassword({ email, password });

    if (signInError || !signedIn.session?.refresh_token) {
      return json({ error: "মোবাইল নম্বর বা পাসওয়ার্ড সঠিক নয়।" }, 401);
    }

    return json({
      success: true,
      refresh_token: signedIn.session.refresh_token,
    });
  } catch {
    return json({ error: "লগইন প্রক্রিয়ায় সার্ভার ত্রুটি হয়েছে।" }, 500);
  }
});
