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
  return [...new Set([phone, phone.slice(1), "0" + phone.slice(4)])];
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
    return json({ error: "Server environment is not configured." }, 500);
  }

  const authHeader = req.headers.get("Authorization") ?? "";
  if (!authHeader.startsWith("Bearer ")) return json({ error: "Unauthorized" }, 401);

  const callerClient = createClient(url, anonKey, {
    global: { headers: { Authorization: authHeader } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const adminClient = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data: callerData, error: callerError } = await callerClient.auth.getUser();
  if (callerError || !callerData.user) return json({ error: "Invalid session" }, 401);

  const { data: callerProfile, error: profileError } = await adminClient
    .from("profiles")
    .select("role, is_active")
    .eq("id", callerData.user.id)
    .maybeSingle();

  if (profileError || callerProfile?.role?.toLowerCase() !== "admin" ||
      callerProfile?.is_active !== true) {
    return json({ error: "Only an active admin can create users." }, 403);
  }

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ error: "Invalid JSON body." }, 400);
  }

  const fullName = String(body.full_name ?? "").trim();
  let phone: string;
  try {
    phone = normalizePhone(String(body.phone ?? ""));
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : "সঠিক মোবাইল নম্বর দিন।" }, 400);
  }
  const password = String(body.password ?? "");
  const role = String(body.role ?? "staff").toLowerCase();

  if (fullName.length < 2) return json({ error: "নাম কমপক্ষে ২ অক্ষরের হতে হবে।" }, 400);
  if (password.length < 8) return json({ error: "Password কমপক্ষে ৮ অক্ষরের হতে হবে।" }, 400);
  if (password.length > 128) return json({ error: "Password খুব বড়।" }, 400);
  if (!["admin", "staff", "user"].includes(role)) return json({ error: "Invalid role." }, 400);

  const { data: existing, error: existingError } = await adminClient
    .from("profiles")
    .select("id")
    .in("phone", phoneVariants(phone))
    .maybeSingle();

  if (existingError) return json({ error: "মোবাইল নম্বর যাচাই করা যায়নি।" }, 500);
  if (existing) return json({ error: "এই মোবাইল নম্বর দিয়ে User আগে থেকেই আছে।" }, 409);

  const email = internalEmail(phone);
  const { data: created, error: createError } = await adminClient.auth.admin.createUser({
    email,
    password,
    email_confirm: true,
    user_metadata: { full_name: fullName, phone },
  });

  if (createError || !created.user) {
    return json({ error: createError?.message ?? "User account could not be created." }, 400);
  }

  const { error: saveProfileError } = await adminClient.from("profiles").upsert({
    id: created.user.id,
    full_name: fullName,
    phone,
    role,
    is_active: true,
  });

  if (saveProfileError) {
    await adminClient.auth.admin.deleteUser(created.user.id);
    return json({ error: "Profile save failed: " + saveProfileError.message }, 500);
  }

  return json({
    success: true,
    user: { id: created.user.id, full_name: fullName, phone, role, is_active: true },
  }, 201);
});
