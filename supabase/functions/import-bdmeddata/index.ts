import { createClient } from "npm:@supabase/supabase-js@2";

const SOURCE_ROOT = "https://raw.githubusercontent.com/sabsar42/Bangladesh-Medicine-Data-Analysis/main/datasets";
const DATASET_DOI = "https://doi.org/10.34740/kaggle/ds/8100082";
const SOURCE_NAME = "BDMedData — DGDA registered medicine snapshot (Dec 2025)";
const SYSTEMS: Record<string, string> = {
  allopathic: "allopathic",
  ayurvedic: "ayurvedic",
  herbal: "herbal",
  homeopathic_and_biochemic: "homeopathic_biochemic",
  unani: "unani",
};

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const reply = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { ...cors, "Content-Type": "application/json" },
});
const value = (row: Record<string, unknown>, ...keys: string[]): string => {
  for (const key of keys) {
    const v = row[key];
    if (v !== undefined && v !== null && String(v).trim() !== "") return String(v).trim();
  }
  return "";
};
const priceValue = (raw: string): number | null => {
  if (!raw) return null;
  const cleaned = raw.replace(/,/g, "").replace(/[^0-9.]/g, "");
  if (!cleaned) return null;
  const n = Number(cleaned);
  return Number.isFinite(n) && n > 0 ? n : null;
};
const norm = (s: string) => s.trim().toLowerCase().replace(/\s+/g, " ");

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return reply({ error: "POST required" }, 405);

  try {
    const url = Deno.env.get("SUPABASE_URL");
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!url || !anonKey || !serviceKey) return reply({ error: "Supabase server environment is incomplete." }, 500);

    const authorization = req.headers.get("Authorization") ?? "";
    if (!authorization.startsWith("Bearer ")) return reply({ error: "Authentication required." }, 401);
    const authDb = createClient(url, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { autoRefreshToken: false, persistSession: false },
    });
    const { data: authData, error: authError } = await authDb.auth.getUser();
    if (authError || !authData.user) return reply({ error: "Invalid login session." }, 401);

    const db = createClient(url, serviceKey, { auth: { autoRefreshToken: false, persistSession: false } });
    const { data: profile, error: profileError } = await db.from("profiles")
      .select("role,is_active").eq("id", authData.user.id).maybeSingle();
    if (profileError || !profile || profile.is_active !== true ||
        !["admin", "super_admin"].includes(String(profile.role).toLowerCase())) {
      return reply({ error: "শুধু সক্রিয় Admin এই ডেটাসেট আমদানি করতে পারবেন।" }, 403);
    }

    const body = await req.json().catch(() => ({}));
    const requested = String(body.system ?? "");
    if (!Object.prototype.hasOwnProperty.call(SYSTEMS, requested)) {
      return reply({ error: "একবারে একটি নির্ধারিত medicine system পাঠান।" }, 400);
    }

    const system = SYSTEMS[requested];
    const sourceResponse = await fetch(`${SOURCE_ROOT}/${requested}.json`, {
      headers: { "User-Agent": "MediStock/1.0 (BDMedData CC0 import)" },
    });
    if (!sourceResponse.ok) return reply({ error: `Source download failed: HTTP ${sourceResponse.status}` }, 502);
    const rows = await sourceResponse.json();
    if (!Array.isArray(rows)) return reply({ error: "Dataset format is not a JSON array." }, 502);

    const { data: existingCompanies, error: readError } = await db.from("pharma_companies").select("id,name");
    if (readError) throw readError;
    const companyMap = new Map<string, string>();
    for (const company of existingCompanies ?? []) {
      const key = norm(String(company.name ?? ""));
      if (key && !companyMap.has(key)) companyMap.set(key, String(company.id));
    }

    const newNames = new Map<string, string>();
    for (const row of rows as Record<string, unknown>[]) {
      const name = value(row, "Name of the Pharmaceutical", "Pharmaceutical", "Company", "manufacturer");
      if (name && !companyMap.has(norm(name))) newNames.set(norm(name), name);
    }

    const now = new Date().toISOString();
    const companyRows = [...newNames.values()].map((name) => ({
      name, source_name: SOURCE_NAME, source_url: DATASET_DOI,
      verified_at: now, is_active: true, updated_at: now,
    }));
    for (let i = 0; i < companyRows.length; i += 150) {
      const { data, error } = await db.from("pharma_companies")
        .insert(companyRows.slice(i, i + 150)).select("id,name");
      if (error) throw error;
      for (const item of data ?? []) companyMap.set(norm(String(item.name)), String(item.id));
    }

    const payload: Record<string, unknown>[] = [];
    let skipped = 0;
    for (const row of rows as Record<string, unknown>[]) {
      const brand = value(row, "Brand Name", "brand_name", "Brand");
      const companyName = value(row, "Name of the Pharmaceutical", "Pharmaceutical", "Company", "manufacturer");
      const generic = requested === "allopathic"
        ? value(row, "Generic Name", "generic_name", "Generic")
        : value(row, "Generic Name and Strength", "Generic Name", "generic_name", "Generic");
      const displayName = brand || generic;
      if (!displayName) { skipped++; continue; }
      const strength = requested === "allopathic" ? value(row, "Strength", "strength") : "";
      const form = value(row, "Dosage Description", "Dosages", "Dosage Form", "Dosage", "dosage_form");
      const price = requested === "allopathic"
        ? priceValue(value(row, "Retail Price(TK.)", "Retail Price (TK.)", "Retail Price", "retail_price")) : null;
      const useFor = value(row, "Use for", "Drug Product Category", "use_for");
      const companyId = companyMap.get(norm(companyName)) ?? null;
      const serial = value(row, "SL", "sl", "Serial");
      const registration = value(row, "DAR", "DAR Number", "registration_number");
      const fallbackKey = [norm(companyName), norm(brand), norm(generic), norm(strength), norm(form)].join("|").slice(0, 500);
      const sourceKey = serial
        ? `bdmeddata|${system}|${serial}`
        : registration
          ? `bdmeddata|${system}|${registration}`
          : `bdmeddata|${system}|${fallbackKey}`;

      payload.push({
        source_key: sourceKey, company_id: companyId, brand_name: displayName,
        generic_name: generic || null,
        description: brand ? null : 'DGDA তালিকায় ব্র্যান্ড নাম উল্লেখ নেই; জেনেরিক নাম তালিকার নাম হিসেবে দেখানো হয়েছে।',
        strength: strength || null, dosage_form: form || null,
        registration_number: registration || null, pack_mrp: price, use_for: useFor || null, therapeutic_system: system,
        source_name: SOURCE_NAME, source_url: DATASET_DOI, source_updated_at: null,
        verified_at: now, data_status: "verified", is_active: true, updated_at: now,
      });
    }

    let upserted = 0;
    for (let i = 0; i < payload.length; i += 500) {
      const { data, error } = await db.from("medicine_master")
        .upsert(payload.slice(i, i + 500), { onConflict: "source_key" }).select("id");
      if (error) throw error;
      upserted += data?.length ?? Math.min(500, payload.length - i);
    }

    return reply({
      success: true, system, companies_added: companyRows.length,
      medicines_imported_or_updated: upserted, skipped,
      snapshot: "2025-12", source: DATASET_DOI,
      attribution: "BDMedData, Absar et al., Scientific Data (2026); dataset released under CC0.",
    });
  } catch (error) {
    console.error("BDMedData import failed:", error);
    return reply({ error: error instanceof Error ? error.message : String(error) }, 500);
  }
});