// Signing vectors for the sekalipay-payment Edge Function.
// The algorithm here is an independent re-implementation from the
// gateway documentation, not a copy of the Deno code: the two must
// agree on every vector below. Run: node verify_sign.mjs
import { createHmac } from "node:crypto";
import assert from "node:assert/strict";

function hmacHex(secret, message) {
  return createHmac("sha256", secret).update(message, "utf8").digest("hex");
}

function encodeParamValue(value) {
  const bytes = Buffer.from(value, "utf8");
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

function buildParams(params) {
  const parts = [];
  for (const key of Object.keys(params).sort()) {
    const v = params[key];
    if (v === null || v === undefined) continue;
    if (Array.isArray(v)) continue;
    if (typeof v === "string") {
      const t = v.trim();
      if (t === "") continue;
      parts.push(encodeParamValue(key) + "=" + encodeParamValue(t));
    } else if (typeof v === "boolean") {
      parts.push(encodeParamValue(key) + "=" + (v ? "1" : "0"));
    } else if (typeof v === "object") {
      for (const [sk, sv] of Object.entries(v)) {
        if (sv === null || sv === undefined) continue;
        if (typeof sv === "boolean") {
          parts.push(
            encodeParamValue(`${key}[${sk}]`) + "=" + (sv ? "1" : "0"),
          );
        } else {
          const s = String(sv).trim();
          if (s === "") continue;
          parts.push(
            encodeParamValue(`${key}[${sk}]`) + "=" + encodeParamValue(s),
          );
        }
      }
    } else {
      parts.push(encodeParamValue(key) + "=" + encodeParamValue(String(v)));
    }
  }
  return parts.join("&");
}

const SECRET = "sk_test_contoh_saja";

// 1. IP-whitelist vector from the docs: HMAC over the raw body.
assert.equal(
  hmacHex(
    SECRET,
    '{"merchant_ref_id":"ORDER-001","amount":50000,"payment_code":"QRIS"}',
  ),
  "f8fbd182f2c14ae0b8a231f0687e4070f095fe1881374f09f6a4634cf021fbfa",
);

// 2. Enhanced HMAC vector from the docs.
const stringToSign =
  "POST|api/v1/gateway/payment|amount=50000&merchant_ref_id=ORDER-001&payment_code=QRIS|1791446400";
assert.equal(
  buildParams({
    merchant_ref_id: "ORDER-001",
    amount: 50000,
    payment_code: "QRIS",
  }),
  "amount=50000&merchant_ref_id=ORDER-001&payment_code=QRIS",
);
assert.equal(
  hmacHex(SECRET, stringToSign),
  "46e51144b78aefcf73342111a465ddd6aede25abdcfbfdbb4c6cf1b792116402",
);

// 3. Webhook vector from the docs: HMAC over the raw body.
assert.equal(
  hmacHex(
    SECRET,
    '{"merchant_ref_id":"ORDER-2026-00184","invoice":"SPY1791446400K3QZ","amount":150000,"fee":1516,"total":151516,"fee_bearer":"customer","net_amount":150000,"status":"paid","paid_at":"2026-10-08 15:05:12"}',
  ),
  "dee1860b8935c5c0445069a478cb6921f6cf83219b189512dd8b1d30b5a7691d",
);

// 4. PARAMS rules: sorted keys, spaces to +, empty strings dropped,
// booleans to 1/0, nested objects keep order and encode brackets.
assert.equal(
  buildParams({
    payment_code: "QRIS_SP",
    customer_name: "Budi Santoso",
    amount: 49000,
    note: "",
    flag: true,
    metadata: { plan: "starter", app: "ranpos" },
    empty: null,
  }),
  "amount=49000&customer_name=Budi+Santoso&flag=1&metadata%5Bplan%5D=starter&metadata%5Bapp%5D=ranpos&payment_code=QRIS_SP",
);

// 5. Encoding: tilde and slash are escaped, space becomes +.
assert.equal(encodeParamValue("a~b/c d"), "a%7Eb%2Fc+d");

// 6. GET status string: empty PARAMS between the pipes.
assert.equal(
  `GET|api/v1/gateway/payment/ORDER-001|${buildParams({})}|1791446400`,
  "GET|api/v1/gateway/payment/ORDER-001||1791446400",
);

// 7. Trimming: surrounding spaces are removed before signing.
assert.equal(
  buildParams({ customer_name: "  Budi  ", amount: 100 }),
  "amount=100&customer_name=Budi",
);

console.log("sekalipay signing vectors: 7/7 pass");
