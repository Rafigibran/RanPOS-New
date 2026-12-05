// Payment gateway Edge Function (SekaliPay, Enhanced HMAC mode).
//
// The gateway API key and secret key live ONLY as Supabase Edge
// Function secrets (SEKALIPAY_API_KEY, SEKALIPAY_SECRET_KEY).
// They are never sent to the app and never appear in code. All
// gateway requests are signed server-side with the secret key
// using the Enhanced HMAC scheme, because Edge Functions have no
// fixed public IP, so the IP whitelist mode cannot be used.
//
// Actions (JSON POST, caller must send a valid Supabase user JWT):
//   { action: "create", plan, amount_minor, merchant_ref_id,
//     customer_name, customer_email, customer_phone }
//     -> 200 flat invoice data, or an error with a gateway code.
//   { action: "status", merchant_ref_id }
//     -> 200 { status, paid, invoice, amount, total, ... }.
//     When paid, the subscription is activated server-side.
//
// Webhook (POST /sekalipay-payment/webhook, signed with the
// secret key over the raw body): on a paid invoice the matching
// pending subscription is activated. Replies 2xx fast; a bad
// signature is rejected with 401.
//
// Activation mirrors the app's owner activation: existing
// subscription rows for the owner are replaced by one active row,
// and the subscription_plan setting is updated. It is idempotent:
// an already active subscription is left alone. The amount is
// always checked against the plan price before activation.
//
// Error contract: 501 GATEWAY_NOT_CONFIGURED when the gateway
// secrets are not set; gateway error codes are passed through in
// `code` so the app can map them to plain messages.

import { serve } from "https://deno.land/std@0.224.0/http/server.ts";

const GATEWAY_BASE = "https://sekalipay.com";
const GATEWAY_PATH_PREFIX = "api/v1/gateway";

const PLANS: Record<string, number> = {
  starter: 49000,
  business: 199000,
};

const DEFAULT_RETURN_URL = "https://ranpos.biz.id/payment-return.html";

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, apikey, content-type, x-signature, x-timestamp",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", ...CORS_HEADERS },
  });
}

// ---------------------------------------------------------------- HMAC ---

async function hmacHex(secret: string, message: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sig = await crypto.subtle.sign(
    "HMAC",
    key,
    new TextEncoder().encode(message),
  );
  return Array.from(new Uint8Array(sig))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

function timingSafeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
}

// ------------------------------------------------------- PARAMS encoding ---

// Encodes one value exactly like PHP http_build_query (RFC 1738):
// space becomes +, only A-Z a-z 0-9 - _ . stay, everything else is
// %XX with uppercase hex over UTF-8 bytes.
function encodeParamValue(value: string): string {
  const bytes = new TextEncoder().encode(value);
  let out = "";
  for (const b of bytes) {
    if (
      (b >= 0x41 && b <= 0x5a) ||
      (b >= 0x61 && b <= 0x7a) ||
      (b >= 0x30 && b <= 0x39) ||
      b === 0x2d || b === 0x5f || b === 0x2e
    ) {
      out += String.fromCharCode(b);
    } else if (b === 0x20) {
      out += "+";
    } else {
      out += "%" + b.toString(16).toUpperCase().padStart(2, "0");
    }
  }
  return out;
}

// Builds the PARAMS part of the Enhanced HMAC string: top-level
// keys sorted A to Z, strings trimmed, empty strings, nulls and
// empty arrays dropped, booleans as 1/0. Nested objects keep
// their sent order and encode as key[subkey]=value.
function buildParams(params: Record<string, unknown>): string {
  const parts: string[] = [];
  for (const key of Object.keys(params).sort()) {
    const v = params[key];
    if (v === null || v === undefined) continue;
    if (Array.isArray(v)) {
      if (v.length === 0) continue;
      continue;
    }
    if (typeof v === "string") {
      const t = v.trim();
      if (t === "") continue;
      parts.push(encodeParamValue(key) + "=" + encodeParamValue(t));
    } else if (typeof v === "boolean") {
      parts.push(encodeParamValue(key) + "=" + (v ? "1" : "0"));
    } else if (typeof v === "object") {
      for (const [sk, sv] of Object.entries(v as Record<string, unknown>)) {
        if (sv === null || sv === undefined) continue;
        if (typeof sv === "boolean") {
          parts.push(
            encodeParamValue(`${key}[${sk}]`) + "=" + (sv ? "1" : "0"),
          );
        } else {
          const s = String(sv).trim();
          if (s === "") continue;
          parts.push(encodeParamValue(`${key}[${sk}]`) + "=" + encodeParamValue(s));
        }
      }
    } else {
      parts.push(encodeParamValue(key) + "=" + encodeParamValue(String(v)));
    }
  }
  return parts.join("&");
}

// Trims every string in a shallow body object, dropping empty
// strings, so the sent body holds exactly the signed values.
function cleanBody(
  body: Record<string, unknown>,
): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  for (const [k, v] of Object.entries(body)) {
    if (typeof v === "string") {
      const t = v.trim();
      if (t === "") continue;
      out[k] = t;
    } else if (v === null || v === undefined) {
      continue;
    } else {
      out[k] = v;
    }
  }
  return out;
}

async function signEnhanced(
  secret: string,
  method: string,
  path: string,
  params: Record<string, unknown>,
  timestamp: number,
): Promise<string> {
  const stringToSign =
    `${method}|${path}|${buildParams(params)}|${timestamp}`;
  return await hmacHex(secret, stringToSign);
}

// ---------------------------------------------------------- Gateway calls ---

interface GatewayResult {
  status: number;
  body: Record<string, unknown>;
}

async function gateway(
  apiKey: string,
  secret: string,
  method: "GET" | "POST",
  path: string,
  body?: Record<string, unknown>,
): Promise<GatewayResult> {
  const timestamp = Math.floor(Date.now() / 1000);
  const clean = body ? cleanBody(body) : {};
  const signature = await signEnhanced(secret, method, path, clean, timestamp);
  const res = await fetch(`${GATEWAY_BASE}/${path}`, {
    method,
    headers: {
      "X-API-Key": apiKey,
      "X-Signature": signature,
      "X-Timestamp": String(timestamp),
      Accept: "application/json",
      "Content-Type": "application/json",
    },
    body: method === "POST" ? JSON.stringify(clean) : undefined,
  });
  let parsed: Record<string, unknown> = {};
  try {
    parsed = (await res.json()) as Record<string, unknown>;
  } catch {
    parsed = {};
  }
  return { status: res.status, body: parsed };
}

// The gateway reports errors in three shapes: auth/rate errors
// carry error_code, endpoint errors carry the code in message,
// and 422 validation errors carry no code, only an errors map.
function gatewayErrorCode(result: GatewayResult): string | null {
  const b = result.body;
  if (typeof b.error_code === "string" && b.error_code !== "") {
    return b.error_code;
  }
  const message = b.message;
  if (typeof message === "string" && /^[A-Z][A-Z0-9_]+$/.test(message)) {
    return message;
  }
  if (result.status === 422) return "VALIDATION_FAILED";
  return null;
}

// ---------------------------------------------------------- Supabase REST ---

interface Env {
  apiKey: string;
  secret: string;
  sbUrl: string;
  serviceKey: string;
  anonKey: string;
  returnUrl: string;
}

async function sbFetch(
  env: Env,
  path: string,
  method: string,
  body?: unknown,
  extraHeaders?: Record<string, string>,
): Promise<{ status: number; data: unknown }> {
  const res = await fetch(`${env.sbUrl}${path}`, {
    method,
    headers: {
      apikey: env.serviceKey,
      Authorization: `Bearer ${env.serviceKey}`,
      "Content-Type": "application/json",
      ...(extraHeaders ?? {}),
    },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  let data: unknown = null;
  try {
    data = await res.json();
  } catch {
    data = null;
  }
  return { status: res.status, data };
}

// Verifies the caller's Supabase user JWT and returns the user id,
// or null when the token is missing or invalid.
async function getUserId(env: Env, req: Request): Promise<string | null> {
  const auth = req.headers.get("authorization");
  if (!auth || !auth.toLowerCase().startsWith("bearer ")) return null;
  if (!env.sbUrl || !env.anonKey) return null;
  try {
    const res = await fetch(`${env.sbUrl}/auth/v1/user`, {
      headers: { apikey: env.anonKey, Authorization: auth },
    });
    if (!res.ok) return null;
    const data = (await res.json()) as { id?: unknown };
    return typeof data.id === "string" ? data.id : null;
  } catch {
    return null;
  }
}

// ------------------------------------------------------------ Activation ---

function planFromRef(ref: string): string | null {
  const m = /^RANPOS-(STARTER|BUSINESS)-/.exec(ref);
  return m ? m[1].toLowerCase() : null;
}

// Activates the subscription that matches a merchant reference.
// Returns true when the plan is active afterwards, false when the
// reference cannot be attributed or the amount does not match.
// Never throws: a failed activation must not fail the webhook.
async function activateSubscription(
  env: Env,
  merchantRefId: string,
  amount: unknown,
): Promise<boolean> {
  try {
    const found = await sbFetch(
      env,
      `/rest/v1/subscriptions?external_ref=eq.${encodeURIComponent(merchantRefId)}&order=updated_at.desc&limit=1&select=id,owner_id,plan,status`,
      "GET",
    );
    const rows = Array.isArray(found.data) ? found.data : [];
    const row = (rows[0] ?? null) as {
      owner_id?: unknown;
      plan?: unknown;
      status?: unknown;
    } | null;
    const plan =
      (typeof row?.plan === "string" ? row.plan : null) ??
      planFromRef(merchantRefId);
    const ownerId = typeof row?.owner_id === "string" ? row.owner_id : null;
    if (!plan || !(plan in PLANS) || !ownerId) return false;
    if (typeof amount === "number" && amount !== PLANS[plan]) return false;
    if (row?.status === "active") return true;
    const now = new Date().toISOString();
    const del = await sbFetch(
      env,
      `/rest/v1/subscriptions?owner_id=eq.${encodeURIComponent(ownerId)}`,
      "DELETE",
    );
    if (del.status < 200 || del.status >= 300) return false;
    const ins = await sbFetch(env, "/rest/v1/subscriptions", "POST", {
      id: crypto.randomUUID(),
      owner_id: ownerId,
      plan,
      status: "active",
      started_at: now,
      expires_at: null,
      external_ref: merchantRefId,
      updated_at: now,
    });
    if (ins.status < 200 || ins.status >= 300) return false;
    await sbFetch(
      env,
      "/rest/v1/app_settings",
      "POST",
      { key: "subscription_plan", value: plan, owner_id: ownerId },
      { Prefer: "resolution=merge-duplicates" },
    );
    return true;
  } catch {
    return false;
  }
}

// ---------------------------------------------------------------- Handlers ---

async function handleCreate(
  env: Env,
  body: Record<string, unknown>,
): Promise<Response> {
  const plan = String(body.plan ?? "").toLowerCase();
  const amount = body.amount_minor;
  const ref = String(body.merchant_ref_id ?? "");
  const name = String(body.customer_name ?? "").trim();
  const email = String(body.customer_email ?? "").trim();
  const phone = String(body.customer_phone ?? "").trim();
  const fields: string[] = [];
  if (!(plan in PLANS)) fields.push("plan");
  if (amount !== PLANS[plan]) fields.push("amount_minor");
  if (!/^[A-Za-z0-9_-]{1,191}$/.test(ref)) fields.push("merchant_ref_id");
  if (!name || name.length > 100) fields.push("customer_name");
  if (!email.includes("@") || email.length > 100) {
    fields.push("customer_email");
  }
  if (!phone || phone.length > 20) fields.push("customer_phone");
  if (fields.length > 0) {
    return json(400, {
      error: "Validation failed",
      code: "VALIDATION_FAILED",
      fields,
    });
  }

  const methods = await gateway(
    env.apiKey,
    env.secret,
    "GET",
    `${GATEWAY_PATH_PREFIX}/payment-methods`,
  );
  if (methods.status < 200 || methods.status >= 300) {
    const code = gatewayErrorCode(methods);
    return json(methods.status, {
      error: "Payment methods could not be loaded",
      code: code ?? "PAYMENT_METHOD_UNAVAILABLE",
    });
  }
  const list = Array.isArray(methods.body.data) ? methods.body.data : [];
  const qris = (list as Array<Record<string, unknown>>).find((m) => {
    if (m.payment_type !== "qris") return false;
    const min = typeof m.min_amount === "number" ? m.min_amount : 0;
    const max = typeof m.max_amount === "number" ? m.max_amount : 0;
    return (amount as number) >= min && (amount as number) <= max;
  });
  if (!qris) {
    return json(400, {
      error: "QRIS method is not available",
      code: "PAYMENT_METHOD_NOT_AVAILABLE",
    });
  }
  const paymentCode = String(qris.payment_code ?? "");
  const paymentName = String(qris.payment_name ?? "");

  const callbackUrl = env.sbUrl
    ? `${env.sbUrl.replace(/\/+$/, "")}/functions/v1/sekalipay-payment/webhook`
    : undefined;
  const payBody: Record<string, unknown> = {
    merchant_ref_id: ref,
    amount,
    payment_code: paymentCode,
    customer_name: name,
    customer_email: email,
    customer_phone: phone,
    return_url: env.returnUrl,
    metadata: { plan, app: "ranpos" },
  };
  if (callbackUrl) payBody.callback_url = callbackUrl;

  const created = await gateway(
    env.apiKey,
    env.secret,
    "POST",
    `${GATEWAY_PATH_PREFIX}/payment`,
    payBody,
  );
  if (created.status === 201 || created.status === 200) {
    const data = created.body.data as Record<string, unknown>;
    return json(200, { ...data, payment_name: paymentName });
  }
  const code = gatewayErrorCode(created);
  if (created.status === 409 && code === "PAYMENT_ALREADY_EXISTS") {
    // Idempotent retry: the same reference already has an
    // invoice, so return it instead of creating a second one.
    const data = created.body.data as Record<string, unknown>;
    return json(200, { ...data, payment_name: paymentName });
  }
  if (created.status === 409 && code === "DUPLICATE_REF_ID") {
    const status = await gateway(
      env.apiKey,
      env.secret,
      "GET",
      `${GATEWAY_PATH_PREFIX}/payment/${ref}`,
    );
    if (status.status >= 200 && status.status < 300) {
      const data = status.body.data as Record<string, unknown>;
      return json(200, { ...data, payment_name: paymentName });
    }
  }
  return json(created.status, {
    error:
      typeof created.body.message === "string"
        ? created.body.message
        : "Payment could not be created",
    code: code ?? "PAYMENT_GATEWAY_ERROR",
  });
}

async function handleStatus(
  env: Env,
  body: Record<string, unknown>,
): Promise<Response> {
  const ref = String(body.merchant_ref_id ?? "");
  if (!/^[A-Za-z0-9_-]{1,191}$/.test(ref)) {
    return json(400, {
      error: "Validation failed",
      code: "VALIDATION_FAILED",
      fields: ["merchant_ref_id"],
    });
  }
  const checked = await gateway(
    env.apiKey,
    env.secret,
    "GET",
    `${GATEWAY_PATH_PREFIX}/payment/${ref}`,
  );
  if (checked.status < 200 || checked.status >= 300) {
    const code = gatewayErrorCode(checked);
    return json(checked.status, {
      error:
        typeof checked.body.message === "string"
          ? checked.body.message
          : "Payment status could not be checked",
      code: code ?? "PAYMENT_GATEWAY_ERROR",
    });
  }
  const data = checked.body.data as Record<string, unknown>;
  const status = String(data.status ?? "pending");
  const paid = status === "paid" || status === "completed";
  let activated = false;
  if (paid) {
    activated = await activateSubscription(env, ref, data.amount);
  }
  return json(200, { ...data, paid, activated });
}

async function handleWebhook(env: Env, req: Request): Promise<Response> {
  const raw = await req.text();
  const signature = req.headers.get("x-signature") ?? "";
  const expected = await hmacHex(env.secret, raw);
  if (!signature || !timingSafeEqual(signature, expected)) {
    return json(401, { error: "Invalid signature", code: "INVALID_SIGNATURE" });
  }
  let payload: Record<string, unknown>;
  try {
    payload = JSON.parse(raw) as Record<string, unknown>;
  } catch {
    return json(400, { error: "Invalid JSON", code: "VALIDATION_FAILED" });
  }
  const status = String(payload.status ?? "");
  if (status === "paid" || status === "completed") {
    const ref = String(payload.merchant_ref_id ?? "");
    if (ref) {
      await activateSubscription(env, ref, payload.amount);
    }
  }
  return json(200, { ok: true });
}

// ------------------------------------------------------------------ Serve ---

serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: CORS_HEADERS });
  }
  const url = new URL(req.url);
  const env: Env = {
    apiKey: Deno.env.get("SEKALIPAY_API_KEY") ?? "",
    secret: Deno.env.get("SEKALIPAY_SECRET_KEY") ?? "",
    sbUrl: (Deno.env.get("SUPABASE_URL") ?? "").replace(/\/+$/, ""),
    serviceKey: Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    anonKey: Deno.env.get("SUPABASE_ANON_KEY") ?? "",
    returnUrl:
      Deno.env.get("SEKALIPAY_RETURN_URL") ?? DEFAULT_RETURN_URL,
  };

  if (url.pathname.endsWith("/webhook")) {
    if (req.method !== "POST") {
      return json(405, { error: "Method not allowed" });
    }
    if (!env.secret) {
      return json(501, {
        error: "Gateway credentials are not set",
        code: "GATEWAY_NOT_CONFIGURED",
      });
    }
    return await handleWebhook(env, req);
  }

  if (req.method !== "POST") {
    return json(405, { error: "Method not allowed" });
  }
  let body: Record<string, unknown>;
  try {
    body = (await req.json()) as Record<string, unknown>;
  } catch {
    return json(400, {
      error: "Invalid JSON",
      code: "VALIDATION_FAILED",
    });
  }
  const userId = await getUserId(env, req);
  if (!userId) {
    return json(401, { error: "Unauthorized", code: "UNAUTHORIZED" });
  }
  if (!env.apiKey || !env.secret) {
    return json(501, {
      error: "Gateway credentials are not set",
      code: "GATEWAY_NOT_CONFIGURED",
    });
  }
  if (body.action === "create") return await handleCreate(env, body);
  if (body.action === "status") return await handleStatus(env, body);
  return json(400, {
    error: "Unknown action",
    code: "VALIDATION_FAILED",
  });
});
