// Pure Firebase ID token verification. No imports, no Deno APIs,
// so the same code is verified with plain Node: see
// verify_firebase.mjs in this folder.
//
// A Firebase ID token is a JWT signed RS256 with one of Google's
// keys for securetoken@system.gserviceaccount.com, published as
// JWKs. Verification: pick the key by the token header's kid,
// check the RS256 signature, then check issuer, audience,
// expiry, subject, and email. Nothing else is trusted: the
// caller must still check email_verified for the confirm-email
// action, because a valid token for an unverified address must
// never confirm a Supabase account.

export interface FirebaseClaims {
  uid: string;
  email: string;
  emailVerified: boolean;
}

export interface FirebaseJwk {
  kid?: string;
  kty?: string;
  n?: string;
  e?: string;
  [key: string]: unknown;
}

function fail(message: string): never {
  throw new Error(message);
}

function base64UrlDecode(input: string): Uint8Array {
  let s = input.replace(/-/g, "+").replace(/_/g, "/");
  while (s.length % 4 !== 0) s += "=";
  const binary = atob(s);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return bytes;
}

function base64UrlEncode(bytes: Uint8Array): string {
  let binary = "";
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(
    /=+$/,
    "",
  );
}

function decodePart(part: string): Record<string, unknown> {
  let text: string;
  try {
    text = new TextDecoder().decode(base64UrlDecode(part));
  } catch {
    fail("Token Firebase tidak valid.");
  }
  try {
    const parsed: unknown = JSON.parse(text!);
    if (typeof parsed !== "object" || parsed === null) {
      fail("Token Firebase tidak valid.");
    }
    return parsed as Record<string, unknown>;
  } catch (e) {
    if (e instanceof Error && e.message === "Token Firebase tidak valid.") {
      throw e;
    }
    fail("Token Firebase tidak valid.");
  }
}

/**
 * Verify a Firebase ID token against Google's published JWKs.
 * fetchKeys returns the current JWK array; it is injected so
 * tests can supply local keys instead of the network. Throws a
 * plain Error when anything does not check out.
 */
export async function verifyFirebaseIdToken(
  idToken: string,
  projectId: string,
  fetchKeys: () => Promise<FirebaseJwk[]>,
): Promise<FirebaseClaims> {
  if (typeof idToken !== "string" || idToken.trim() === "") {
    fail("Token Firebase tidak valid.");
  }
  const parts = idToken.trim().split(".");
  if (parts.length !== 3) fail("Token Firebase tidak valid.");
  const header = decodePart(parts[0]);
  const payload = decodePart(parts[1]);
  if (header.alg !== "RS256") fail("Token Firebase tidak valid.");
  const kid = header.kid;
  if (typeof kid !== "string" || kid === "") {
    fail("Token Firebase tidak valid.");
  }
  const keys = await fetchKeys();
  const jwk = keys.find((k) => k.kid === kid);
  if (!jwk || jwk.kty !== "RSA" || !jwk.n || !jwk.e) {
    fail("Kunci penanda token tidak ditemukan.");
  }
  let key: CryptoKey;
  try {
    key = await crypto.subtle.importKey(
      "jwk",
      jwk as JsonWebKey,
      { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
      false,
      ["verify"],
    );
  } catch {
    fail("Token Firebase tidak valid.");
  }
  const signingInput = new TextEncoder().encode(parts[0] + "." + parts[1]);
  const signature = base64UrlDecode(parts[2]);
  let valid = false;
  try {
    valid = await crypto.subtle.verify(
      "RSASSA-PKCS1-v1_5",
      key!,
      signature,
      signingInput,
    );
  } catch {
    valid = false;
  }
  if (!valid) fail("Token Firebase tidak valid.");

  const now = Math.floor(Date.now() / 1000);
  if (payload.iss !== `https://securetoken.google.com/${projectId}`) {
    fail("Token Firebase tidak valid.");
  }
  if (payload.aud !== projectId) fail("Token Firebase tidak valid.");
  if (typeof payload.exp !== "number" || payload.exp <= now) {
    fail("Token Firebase sudah kedaluwarsa.");
  }
  if (typeof payload.sub !== "string" || payload.sub === "") {
    fail("Token Firebase tidak valid.");
  }
  if (typeof payload.email !== "string" || payload.email === "") {
    fail("Token Firebase tidak valid.");
  }
  return {
    uid: payload.sub as string,
    email: payload.email as string,
    emailVerified: payload.email_verified === true,
  };
}

// Kept exported for the Node vectors, which check the round trip
// through the same encode path the tests use to mint tokens.
export function __encodeForTest(bytes: Uint8Array): string {
  return base64UrlEncode(bytes);
}
