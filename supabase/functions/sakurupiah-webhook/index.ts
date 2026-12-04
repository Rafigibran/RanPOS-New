// SakuRupiah webhook stub.
//
// HONEST STATUS: the signature and HMAC scheme are NOT verified
// against official SakuRupiah documentation. This stub returns 501
// until the owner verifies the scheme from the official docs and
// implements verification with SAKURUPIAH_WEBHOOK_SECRET. Never
// mark a subscription paid from an unverified callback.

import { serve } from "https://deno.land/std@0.224.0/http/server.ts";

serve(async (_req: Request) => {
  return new Response(
    JSON.stringify({
      error:
        "Webhook verification is not implemented yet. Verify the HMAC scheme in the official SakuRupiah docs, then implement it here with SAKURUPIAH_WEBHOOK_SECRET.",
    }),
    { status: 501, headers: { "Content-Type": "application/json" } },
  );
});
