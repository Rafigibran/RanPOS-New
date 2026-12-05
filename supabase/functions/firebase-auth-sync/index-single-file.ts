// Single-file variant of firebase-auth-sync, for pasting into the
// Supabase Dashboard function editor in one go. Logic is identical
// to index.ts + verify_firebase.ts; the two-file version stays
// canonical. The Supabase CLI does not run in Termux (it refuses
// the Android platform), so deploying from the dashboard is the
// supported path from a phone.

import { serve } from "https://deno.land/std@0.224.0/http/server.ts";

// --- Firebase ID token verification (from verify_firebase.ts) ---
interface FirebaseClaims {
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

// --- HTTP handler ---
// Firebase to Supabase account sync (reset and verification only).
//
// The app signs in with Firebase Auth only to prove an email
// action: a password reset, or an email verification. This
// function verifies the Firebase ID token and copies the result
// to the matching Supabase Auth account with the service role
// key, which never leaves the server. The token and any new
// password are never logged or stored.
//
// POST { action: "confirm-email" | "sync-password",
//        idToken: string, password?: string }
// 200 { ok: true }
// 400 unknown action, bad input, or unverified email for confirm
// 401 invalid, expired, or wrong-project token
// 404 no Supabase account for the token email
// 501 server secrets are not set (FIREBASE_PROJECT_ID,
//     SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY)
// 502 the Supabase Admin API could not be reached


const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const JWK_URL =
  "https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com";

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", ...CORS_HEADERS },
  });
}

async function fetchGoogleKeys(): Promise<FirebaseJwk[]> {
  const res = await fetch(JWK_URL);
  if (!res.ok) throw new Error("Kunci Google tidak bisa diambil.");
  const data = await res.json() as { keys?: FirebaseJwk[] };
  if (!Array.isArray(data.keys)) throw new Error("Kunci Google tidak valid.");
  return data.keys;
}

async function findSupabaseUserId(
  supabaseUrl: string,
  serviceRoleKey: string,
  email: string,
): Promise<string | null> {
  const wanted = email.toLowerCase();
  for (let page = 1; page <= 10; page++) {
    const res = await fetch(
      `${supabaseUrl}/auth/v1/admin/users?page=${page}&per_page=100`,
      {
        headers: {
          "apikey": serviceRoleKey,
          "Authorization": `Bearer ${serviceRoleKey}`,
        },
      },
    );
    if (!res.ok) throw new Error("Layanan akun tidak bisa dihubungi.");
    const data = await res.json() as {
      users?: Array<{ id?: string; email?: string }>;
    };
    const users = data.users ?? [];
    for (const u of users) {
      if ((u.email ?? "").toLowerCase() === wanted && u.id) return u.id;
    }
    if (users.length < 100) return null;
  }
  return null;
}

async function updateSupabaseUser(
  supabaseUrl: string,
  serviceRoleKey: string,
  userId: string,
  patch: Record<string, unknown>,
): Promise<boolean> {
  const res = await fetch(
    `${supabaseUrl}/auth/v1/admin/users/${userId}`,
    {
      method: "PUT",
      headers: {
        "apikey": serviceRoleKey,
        "Authorization": `Bearer ${serviceRoleKey}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify(patch),
    },
  );
  return res.ok;
}

serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: CORS_HEADERS });
  }
  if (req.method !== "POST") {
    return json(405, { error: "Method not allowed" });
  }
  const projectId = Deno.env.get("FIREBASE_PROJECT_ID") ?? "";
  const supabaseUrl = (Deno.env.get("SUPABASE_URL") ?? "").replace(/\/+$/, "");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  if (!projectId || !supabaseUrl || !serviceRoleKey) {
    return json(501, {
      error:
        "Sinkronisasi akun belum disiapkan. Set FIREBASE_PROJECT_ID, SUPABASE_URL, dan SUPABASE_SERVICE_ROLE_KEY as Supabase Edge Function secrets. See docs/firebase-auth-setup.md.",
    });
  }
  let body: { action?: string; idToken?: string; password?: string };
  try {
    body = await req.json();
  } catch {
    return json(400, { error: "Invalid JSON" });
  }
  const action = body.action ?? "";
  if (action !== "confirm-email" && action !== "sync-password") {
    return json(400, { error: "Unknown action" });
  }
  if (typeof body.idToken !== "string" || body.idToken.trim() === "") {
    return json(400, { error: "Token Firebase tidak ada." });
  }
  let newPassword: string | null = null;
  if (action === "sync-password") {
    if (typeof body.password !== "string" || body.password.length < 6) {
      return json(400, { error: "Kata sandi baru minimal 6 karakter." });
    }
    newPassword = body.password;
  }
  let claims;
  try {
    claims = await verifyFirebaseIdToken(
      body.idToken,
      projectId,
      fetchGoogleKeys,
    );
  } catch (e) {
    return json(401, {
      error: e instanceof Error ? e.message : "Token Firebase tidak valid.",
    });
  }
  if (action === "confirm-email" && !claims.emailVerified) {
    return json(400, {
      error: "Email belum terverifikasi di Firebase.",
    });
  }
  let userId: string | null;
  try {
    userId = await findSupabaseUserId(supabaseUrl, serviceRoleKey, claims.email);
  } catch {
    return json(502, { error: "Layanan akun tidak bisa dihubungi." });
  }
  if (userId === null) {
    return json(404, { error: "Akun tidak ditemukan." });
  }
  const patch = action === "confirm-email"
    ? { email_confirm: true }
    : { password: newPassword };
  let updated: boolean;
  try {
    updated = await updateSupabaseUser(supabaseUrl, serviceRoleKey, userId, patch);
  } catch {
    return json(502, { error: "Layanan akun tidak bisa dihubungi." });
  }
  if (!updated) {
    return json(502, { error: "Perubahan akun gagal disimpan." });
  }
  return json(200, { ok: true });
});
