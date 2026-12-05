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

import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import {
  verifyFirebaseIdToken,
  type FirebaseJwk,
} from "./verify_firebase.ts";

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
