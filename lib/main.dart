
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (req: Request) => {
  const json = (data: unknown, status = 200) =>
    new Response(JSON.stringify(data), {
      status,
      headers: {
        ...corsHeaders,
        "Content-Type": "application/json",
      },
    });

  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return json({ error: "Method not allowed" }, 405);
  }

  try {
    const { phone, password } = await req.json();

    if (!phone || !password) {
      return json(
        { error: "মোবাইল নম্বর ও পাসওয়ার্ড দিন" },
        400
      );
    }

    let normalizedPhone = String(phone).replace(/\s/g, "");

    if (/^01\d{9}$/.test(normalizedPhone)) {
      normalizedPhone = "+88" + normalizedPhone;
    } else if (/^8801\d{9}$/.test(normalizedPhone)) {
      normalizedPhone = "+" + normalizedPhone;
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceKey = Deno.env.get("MEDISTOCK_SERVICE_KEY")!;
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;

    if (!supabaseUrl || !serviceKey || !anonKey) {
      return json({ error: "Server configuration error" }, 500);
    }

    const adminClient = createClient(
      supabaseUrl,
      serviceKey,
      { auth: { persistSession: false } }
    );

    const { data: profile, error: profileError } =
      await adminClient
        .from("profiles")
        .select("id, is_active")
        .eq("phone", normalizedPhone)
        .maybeSingle();

    if (
      profileError ||
      !profile ||
      profile.is_active !== true
    ) {
      return json(
        { error: "লগইন তথ্য সঠিক নয়" },
        401
      );
    }

    const { data: userData, error: userError } =
      await adminClient.auth.admin.getUserById(profile.id);

    const email = userData.user?.email;

    if (userError || !email) {
      return json(
        { error: "লগইন তথ্য সঠিক নয়" },
        401
      );
    }

    const authClient = createClient(
      supabaseUrl,
      anonKey,
      { auth: { persistSession: false } }
    );

    const { data, error } =
      await authClient.auth.signInWithPassword({
        email: email,
        password: String(password),
      });

    if (error || !data.session) {
      return json(
        { error: "লগইন তথ্য সঠিক নয়" },
        401
      );
    }

    return json({
      access_token: data.session.access_token,
      refresh_token: data.session.refresh_token,
      user: {
        id: data.user.id,
        email: data.user.email,
      },
    });

  } catch (error) {
    console.error("Mobile login error:", error);

    return json(
      { error: "অনুরোধ সম্পন্ন করা যায়নি" },
      400
    );
  }
});
