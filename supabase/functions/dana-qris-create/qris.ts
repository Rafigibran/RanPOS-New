// Pure EMVCo QRIS payload helpers. No imports, no Deno APIs, so
// this file can be verified with plain Node: `node verify_qris.mjs`
// (see the vectors there, including a round trip against a real
// DANA payload from the official docs).
//
// A static merchant QRIS is a TLV string: each field is a 2-digit
// tag, a 2-digit length, and a value. A dynamic QRIS is the same
// string with tag 01 (point of initiation) set to "12" and tag 54
// (transaction amount) added, then tag 63 (CRC) recomputed. The
// merchant identity, name, city and any additional data are
// preserved byte for byte.

export interface QrTag {
  id: string;
  value: string;
}

function fail(message: string): never {
  throw new Error(message);
}

/** CRC-16/CCITT-FALSE over the ASCII payload (poly 0x1021, init 0xFFFF). */
export function crc16Hex(data: string): string {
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
export function parsePayload(payload: string): QrTag[] {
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
export function buildDynamicQris(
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
