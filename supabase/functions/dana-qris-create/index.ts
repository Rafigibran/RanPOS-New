// Dynamic QRIS Edge Function (Jalur B, QRIS statis milik owner).
//
// The owner's static merchant QRIS payload is stored ONLY as the
// Supabase Edge Function secret QRIS_STATIC. This function turns
// it into a dynamic QRIS for the requested plan price. The secret
// never leaves the server: the app receives only the generated
// dynamic string, which is safe to display as a QR code.
//
// No payment verification happens here: QRIS has no expiry and no
// status callback on this path. The owner checks the DANA Bisnis
// notification or balance, then activates the plan with an owner
// PIN in the app. Until activation, the old plan stays active.
//
// POST { plan: "starter" | "business", amount_minor: 49000 | 199000 }
// 200 { qris, reference, amount, plan, message }
// 400 unknown plan, amount mismatch, or invalid stored payload
// 501 QRIS_STATIC secret is not set

import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { buildDynamicQris } from "./qris.ts";

const PLANS: Record<string, number> = {
  STARTER: 49000,
  BUSINESS: 199000,
};

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", ...CORS_HEADERS },
  });
}

serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: CORS_HEADERS });
  }
  if (req.method !== "POST") {
    return json(405, { error: "Method not allowed" });
  }
  let body: { plan?: string; amount_minor?: number };
  try {
    body = await req.json();
  } catch {
    return json(400, { error: "Invalid JSON" });
  }
  const plan = (body.plan ?? "").toUpperCase();
  if (!(plan in PLANS)) {
    return json(400, { error: "Unknown plan" });
  }
  if (body.amount_minor !== PLANS[plan]) {
    return json(400, { error: "Amount does not match plan" });
  }
  const staticPayload = Deno.env.get("QRIS_STATIC");
  if (!staticPayload) {
    return json(501, {
      error:
        "QRIS belum disiapkan. Set QRIS_STATIC (string QRIS statis dari DANA Bisnis) as a Supabase Edge Function secret. See docs/dana-qris-setup.md.",
    });
  }
  let qris: string;
  try {
    qris = buildDynamicQris(staticPayload, PLANS[plan]);
  } catch (e) {
    return json(400, {
      error:
        "String QRIS statis yang tersimpan tidak valid: " +
        (e instanceof Error ? e.message : "periksa secret QRIS_STATIC."),
    });
  }
  const reference =
    "RP" + Date.now().toString().slice(-8) + String(Math.floor(Math.random() * 90) + 10);
  return json(200, {
    qris,
    reference,
    amount: PLANS[plan],
    plan: plan.toLowerCase(),
    message:
      "Pindai kode QRIS ini dengan dompet digital atau m-banking lain.",
  });
});
