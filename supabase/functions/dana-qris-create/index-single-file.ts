// Single-file variant of dana-qris-create, for pasting into the
// Supabase Dashboard function editor in one go. Logic is identical
// to index.ts + qris.ts; the two-file version stays canonical.
// The Supabase CLI does not run in Termux (it refuses the Android
// platform), so deploying from the dashboard is the supported
// path from a phone.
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

// --- EMVCo QRIS payload helpers (from qris.ts) ---
//
// A static merchant QRIS is a TLV string: each field is a 2-digit
// tag, a 2-digit length, and a value. A dynamic QRIS is the same
// string with tag 01 (point of initiation) set to "12" and tag 54
// (transaction amount) added, then tag 63 (CRC) recomputed. The
// merchant identity, name, city and any additional data are
// preserved byte for byte.

interface QrTag {
  id: string;
  value: string;
}

function fail(message: string): never {
  throw new Error(message);
}

/** CRC-16/CCITT-FALSE over the ASCII payload (poly 0x1021, init 0xFFFF). */
function crc16Hex(data: string): string {
  let crc = 0xffff;
  for (let i = 0; i < data.length; i++) {
    crc ^= data.charCodeAt(i) << 8;
    for (let j = 0; j < 8; j++) {
      crc = (crc & 0x8000) !== 0
        ? ((crc << 1) ^ 0x1021) & 0xffff
        : (crc << 1) & 0xffff;
    }
  }
  return crc.toString(16).toUpperCase().padStart(4, "0");
}

/** Parse a TLV payload into tags. Stops after the CRC tag (63). */
function parsePayload(payload: string): QrTag[] {
  const tags: QrTag[] = [];
  let i = 0;
  while (i < payload.length) {
    if (i + 4 > payload.length) fail("Payload QRIS tidak valid.");
    const id = payload.slice(i, i + 2);
    const len = Number.parseInt(payload.slice(i + 2, i + 4), 10);
    if (!/^\d{2}$/.test(id) || Number.isNaN(len)) {
      fail("Payload QRIS tidak valid.");
    }
    const value = payload.slice(i + 4, i + 4 + len);
    if (value.length !== len) fail("Payload QRIS tidak valid.");
    tags.push({ id, value });
    i += 4 + len;
    if (id === "63") break;
  }
  if (tags.length === 0) fail("Payload QRIS tidak valid.");
  return tags;
}

function encodeTag(tag: QrTag): string {
  if (tag.value.length > 99) fail("Payload QRIS tidak valid.");
  return tag.id + String(tag.value.length).padStart(2, "0") + tag.value;
}

/**
 * Build a dynamic QRIS payload from a static merchant payload and
 * an amount in rupiah (whole rupiah, e.g. 49000). The static
 * payload must start with tag 00 value "01" and carry a CRC tag.
 */
function buildDynamicQris(
  staticPayload: string,
  amountRupiah: number,
): string {
  if (!Number.isInteger(amountRupiah) || amountRupiah <= 0) {
    fail("Nominal harus bilangan bulat positif.");
  }
  // Only trim the ends: spaces inside values (e.g. a city name)
  // are part of the payload and must be preserved byte for byte.
  const clean = staticPayload.trim();
  if (!clean.startsWith("000201")) {
    fail("Payload QRIS tidak valid: harus diawali 000201.");
  }
  const tags = parsePayload(clean);
  if (!tags.some((t) => t.id === "63")) {
    fail("Payload QRIS tidak valid: tidak ada kode CRC.");
  }
  const out: QrTag[] = [];
  for (const tag of tags) {
    if (tag.id === "63" || tag.id === "54") continue;
    if (tag.id === "01") {
      out.push({ id: "01", value: "12" });
      continue;
    }
    out.push(tag);
  }
  if (!out.some((t) => t.id === "01")) {
    out.splice(1, 0, { id: "01", value: "12" });
  }
  out.push({ id: "54", value: String(amountRupiah) });
  out.sort((a, b) => Number.parseInt(a.id, 10) - Number.parseInt(b.id, 10));
  const body = out.map(encodeTag).join("");
  const withCrcTag = body + "6304";
  return withCrcTag + crc16Hex(withCrcTag);
}

// --- HTTP handler ---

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
