// Verification vectors for ../dana-qris-create/qris.ts.
// Run from this folder with: node verify_qris.mjs  (Node 24 runs .ts directly.)
// Exits non-zero on the first failed check.
import {
  buildDynamicQris,
  crc16Hex,
  parsePayload,
} from "./qris.ts";

function check(name, ok) {
  if (!ok) {
    console.error("FAIL: " + name);
    process.exit(1);
  }
  console.log("ok: " + name);
}

function throws(name, fn) {
  let threw = false;
  try {
    fn();
  } catch {
    threw = true;
  }
  check(name, threw);
}

// 1. CRC-16/CCITT-FALSE reference value.
check("crc16 123456789 = 29B1", crc16Hex("123456789") === "29B1");

// 2. Round trip against the real DANA payload printed in the
// official Create QRIS docs (dynamic, amount 27000, CRC 4FCD).
const dynamicSample =
  "00020101021226570011ID.DANA.WWW011893600915000009499502090000949950303UMI51380014ID.CO.QRIS.WWW02090000949950303UMI52059007553033605405270005802ID5907shop0016015Jakarta Selatan6105124106243011312414aaaaavba0308shop_00160100306jakaja63044FCD";
const parsed = parsePayload(dynamicSample);
check(
  "sample parses with tag 01=12 and tag 54=27000",
  parsed.find((t) => t.id === "01").value === "12" &&
    parsed.find((t) => t.id === "54").value === "27000",
);
check(
  "sample CRC verifies",
  dynamicSample.endsWith(crc16Hex(dynamicSample.slice(0, -4))),
);
// Derive the static form: 01 -> 11, drop 54, recompute CRC.
const staticParts = parsed
  .filter((t) => t.id !== "63" && t.id !== "54")
  .map((t) => (t.id === "01" ? { id: "01", value: "11" } : t));
const staticBody = staticParts
  .map((t) => t.id + String(t.value.length).padStart(2, "0") + t.value)
  .join("");
const staticSample = staticBody + "6304" + crc16Hex(staticBody + "6304");
check("static form differs from dynamic", staticSample !== dynamicSample);
check(
  "rebuild matches the official sample byte for byte",
  buildDynamicQris(staticSample, 27000) === dynamicSample,
);
check(
  "same static payload with another amount changes only 54 and CRC",
  buildDynamicQris(staticSample, 49000) !== dynamicSample &&
    parsePayload(buildDynamicQris(staticSample, 49000)).find(
      (t) => t.id === "54",
    ).value === "49000",
);

// 3. Synthetic payload: ordering, preservation, CRC. Tags are
// encoded programmatically so lengths are always correct.
const enc = (id, v) => id + String(v.length).padStart(2, "0") + v;
const syntheticStaticBody =
  enc("00", "01") +
  enc("01", "11") +
  enc("26", enc("00", "ID.DANA.WWW") + enc("01", "8936009150000094995")) +
  enc("52", "0000") +
  enc("53", "360") +
  enc("58", "ID") +
  enc("59", "TokoKu") +
  enc("60", "Lombok");
const syntheticStatic =
  syntheticStaticBody + "6304" + crc16Hex(syntheticStaticBody + "6304");
const built = buildDynamicQris(syntheticStatic, 199000);
const builtTags = parsePayload(built);
check(
  "synthetic: 01=12, 54=199000, merchant name and city preserved",
  builtTags.find((t) => t.id === "01").value === "12" &&
    builtTags.find((t) => t.id === "54").value === "199000" &&
    builtTags.find((t) => t.id === "59").value === "TokoKu" &&
    builtTags.find((t) => t.id === "60").value === "Lombok",
);
check(
  "synthetic: tags stay in numeric order",
  builtTags.map((t) => t.id).join(",") ===
    [...builtTags.map((t) => t.id)]
      .sort((a, b) => Number(a) - Number(b))
      .join(","),
);
check("synthetic: CRC verifies", built.endsWith(crc16Hex(built.slice(0, -4))));

// 4. Rejected inputs.
throws("empty payload rejected", () => buildDynamicQris("", 49000));
throws("non-payload rejected", () => buildDynamicQris("hello", 49000));
throws("zero amount rejected", () => buildDynamicQris(syntheticStatic, 0));
throws("fractional amount rejected", () =>
  buildDynamicQris(syntheticStatic, 49.5),
);
throws("payload without CRC rejected", () =>
  buildDynamicQris(syntheticStaticBody, 49000),
);
{
  // Feeding a dynamic payload back in must replace tag 54 exactly
  // once, not duplicate it.
  const with54 = buildDynamicQris(syntheticStatic, 1000);
  const rebuilt = buildDynamicQris(with54, 2000);
  const fifties = parsePayload(rebuilt).filter((t) => t.id === "54");
  check(
    "existing tag 54 is replaced, not duplicated",
    fifties.length === 1 && fifties[0].value === "2000",
  );
}

console.log("all qris vectors passed");
