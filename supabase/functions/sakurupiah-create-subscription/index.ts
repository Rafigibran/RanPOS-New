// SakuRupiah subscription Edge Function.
//
// HONEST STATUS: the SakuRupiah request format and endpoint are NOT
// verified against official SakuRupiah documentation in this repo.
// This function is a clearly marked stub: it validates the plan and
// the server secrets, and returns HTTP 501 until the owner fills in
// the verified endpoint and payload from the official docs and sets
// SAKURUPIAH_API_BASE. It never fabricates a payment URL and the
// Flutter app surfaces the 501 as a setup message, never success.
// Secrets are read only from Deno.env, never from the app.

import { serve } from "https://deno.land/std@0.224.0/http/server.ts";

const PLANS: Record<string, number> = {
  STARTER: 49000,
  BUSINESS: 199000,
};

serve(async (req: Request) => {
  if (req.method !== "POST") {
    return new Response(JSON.stringify({ error: "Method not allowed" }), {
      status: 405,
      headers: { "Content-Type": "application/json" },
    });
  }
  let body: { plan?: string; amount_minor?: number };
  try {
    body = await req.json();
  } catch {
    return new Response(JSON.stringify({ error: "Invalid JSON" }), {
      status: 400,
      headers: { "Content-Type": "application/json" },
    });
  }
  const plan = (body.plan ?? "").toUpperCase();
  if (!(plan in PLANS)) {
    return new Response(JSON.stringify({ error: "Unknown plan" }), {
      status: 400,
      headers: { "Content-Type": "application/json" },
    });
  }
  if (body.amount_minor !== PLANS[plan]) {
    return new Response(JSON.stringify({ error: "Amount does not match plan" }), {
      status: 400,
      headers: { "Content-Type": "application/json" },
    });
  }
  const apiId = Deno.env.get("SAKURUPIAH_API_ID");
  const apiKey = Deno.env.get("SAKURUPIAH_API_KEY");
  const apiBase = Deno.env.get("SAKURUPIAH_API_BASE");
  if (!apiId || !apiKey || !apiBase) {
    return new Response(
      JSON.stringify({
        error:
          "SakuRupiah is not configured. Set SAKURUPIAH_API_ID, SAKURUPIAH_API_KEY and SAKURUPIAH_API_BASE (verified endpoint from official SakuRupiah docs) as Supabase Edge Function secrets.",
      }),
      { status: 501, headers: { "Content-Type": "application/json" } },
    );
  }
  // TODO(owner): replace this 501 with the verified SakuRupiah call
  // using apiBase, apiId and apiKey, after reading the official docs.
  // Return { payment_url, reference, message } on success.
  return new Response(
    JSON.stringify({
      error:
        "SakuRupiah endpoint wiring is pending verification against official docs. See docs/sakurupiah-setup.md.",
    }),
    { status: 501, headers: { "Content-Type": "application/json" } },
  );
});
