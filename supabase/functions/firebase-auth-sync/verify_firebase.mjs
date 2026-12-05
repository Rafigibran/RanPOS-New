// Vectors for verify_firebase.ts. Run from this folder with:
//   node verify_firebase.mjs   (Node 24 runs .ts directly.)
// A fresh RSA keypair is generated, tokens are minted with
// node:crypto, and the same module code the Edge Function uses
// verifies them. No network and no real Firebase project.

import { generateKeyPairSync, sign } from "node:crypto";
import { verifyFirebaseIdToken } from "./verify_firebase.ts";

const PROJECT = "ranpos-test";
const KID = "test-key-1";

const { publicKey, privateKey } = generateKeyPairSync("rsa", {
  modulusLength: 2048,
  publicKeyEncoding: { type: "spki", format: "jwk" },
  privateKeyEncoding: { type: "pkcs8", format: "pem" },
});
publicKey.kid = KID;

function b64url(input) {
  return Buffer.from(input).toString("base64url");
}

function mint(overrides = {}, headerOverrides = {}) {
  const now = Math.floor(Date.now() / 1000);
  const payload = {
    iss: `https://securetoken.google.com/${PROJECT}`,
    aud: PROJECT,
    sub: "firebase-uid-123",
    email: "pemilik@usaha.id",
    email_verified: true,
    iat: now,
    exp: now + 3600,
    ...overrides,
  };
  const header = { alg: "RS256", kid: KID, typ: "JWT", ...headerOverrides };
  const signingInput = `${b64url(JSON.stringify(header))}.${b64url(JSON.stringify(payload))}`;
  const signature = sign("sha256", Buffer.from(signingInput), privateKey);
  return `${signingInput}.${Buffer.from(signature).toString("base64url")}`;
}

const fetchKeys = async () => [publicKey];

async function expectReject(name, token, project = PROJECT) {
  try {
    await verifyFirebaseIdToken(token, project, fetchKeys);
  } catch (e) {
    console.log(`ok: ${name} rejected (${e.message})`);
    return;
  }
  throw new Error(`${name} was accepted, expected rejection`);
}

const good = mint();
const claims = await verifyFirebaseIdToken(good, PROJECT, fetchKeys);
if (claims.uid !== "firebase-uid-123") throw new Error("uid mismatch");
if (claims.email !== "pemilik@usaha.id") throw new Error("email mismatch");
if (claims.emailVerified !== true) throw new Error("email_verified mismatch");
console.log("ok: valid token verifies with uid, email, email_verified");

await expectReject("tampered payload", good.slice(0, -6) + "AAAAAA");
await expectReject("expired token", mint({ exp: Math.floor(Date.now() / 1000) - 10 }));
await expectReject("wrong audience", mint({ aud: "other-project" }));
await expectReject("wrong issuer", mint({ iss: "https://securetoken.google.com/other" }));
await expectReject("wrong project", good, "another-project");
const unverified = await verifyFirebaseIdToken(mint({ email_verified: false }), PROJECT, fetchKeys);
if (unverified.emailVerified !== false) throw new Error("email_verified flag wrong");
console.log("ok: unverified email token verifies with emailVerified false");

console.log("all firebase vectors passed");
