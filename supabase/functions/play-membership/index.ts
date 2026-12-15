import { createClient } from "npm:@supabase/supabase-js@2.49.8";
import { importPKCS8, SignJWT } from "npm:jose@5.10.0";

const api =
  "https://androidpublisher.googleapis.com/androidpublisher/v3/applications/com.manav.expense.expense_tracker/";
const role = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const db = createClient(Deno.env.get("SUPABASE_URL")!, role, {
  auth: { persistSession: false },
});

async function accessToken() {
  const service = JSON.parse(Deno.env.get("PLAY_SERVICE_ACCOUNT_JSON")!);
  const url = "https://oauth2.googleapis.com/token";
  const assertion = await new SignJWT({
    scope: "https://www.googleapis.com/auth/androidpublisher",
  })
    .setProtectedHeader({ alg: "RS256" }).setIssuer(service.client_email)
    .setAudience(url).setIssuedAt().setExpirationTime("45m")
    .sign(await importPKCS8(service.private_key, "RS256"));
  const res = await fetch(url, {
    method: "POST",
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });
  if (!res.ok) throw Error("Play authorization failed");
  return (await res.json()).access_token as string;
}

async function verify(receipt: string, buyer: string, bearer: string) {
  const observed = new Date().toISOString();
  const headers = { Authorization: "Bearer " + bearer };
  const token = encodeURIComponent(receipt);
  const res = await fetch(api + "purchases/subscriptionsv2/tokens/" + token, {
    headers,
  });
  if (!res.ok) throw Error("Play lookup failed");
  const sub = await res.json();
  const hash = Array.from(
    new Uint8Array(
      await crypto.subtle.digest("SHA-256", new TextEncoder().encode(buyer)),
    ),
  )
    .map((v) => v.toString(16).padStart(2, "0")).join("");
  if (
    sub.externalAccountIdentifiers?.obfuscatedExternalAccountId !== hash ||
    sub.lineItems?.length !== 1
  ) return false;
  const item = sub.lineItems[0];
  const sku = item.productId;
  if (
    !/^(personal_(monthly|yearly)|family_yearly_[1-4])$/.test(sku) ||
    item.offerDetails?.basePlanId !== "standard"
  ) return false;
  let play_state = sub.subscriptionState;
  const ends = item.expiryTime;
  const play_order = item.latestSuccessfulOrderId;
  if (!ends || !play_order || !sub.startTime) return false;
  const paid = [
    "SUBSCRIPTION_STATE_ACTIVE",
    "SUBSCRIPTION_STATE_CANCELED",
    "SUBSCRIPTION_STATE_IN_GRACE_PERIOD",
  ].includes(play_state);
  let paid_paise = 0;
  let started = sub.startTime;
  if (paid) {
    const orderResponse = await fetch(
      api + "orders/" + encodeURIComponent(play_order),
      { headers },
    );
    if (!orderResponse.ok) throw Error("Order lookup failed");
    const order = await orderResponse.json();
    if (
      order.purchaseToken !== receipt || order.total?.currencyCode !== "INR"
    ) return false;
    if (order.state === "REFUNDED") play_state = "REFUNDED";
    else if (!["PROCESSED", "PARTIALLY_REFUNDED"].includes(order.state)) {
      throw Error("Order incomplete");
    }
    paid_paise = Math.round(
      Number(order.total.units ?? 0) * 100 +
        Number(order.total.nanos ?? 0) / 1e7,
    );
    if (!Number.isSafeInteger(paid_paise) || paid_paise <= 0) return false;
    started = order.createTime ?? sub.startTime;
  }
  const { data: active, error } = await db.rpc("apply_play_receipt", {
    receipt,
    buyer,
    sku,
    play_order,
    paid_paise,
    started,
    ends,
    play_state,
    observed,
    is_test: !!sub.testPurchase,
  });
  if (error) throw Error("Entitlement update failed");
  if (active && sub.acknowledgementState === "ACKNOWLEDGEMENT_STATE_PENDING") {
    const ack = await fetch(
      api + "purchases/subscriptions/" + sku + "/tokens/" + token +
        ":acknowledge",
      {
        method: "POST",
        headers: { ...headers, "Content-Type": "application/json" },
        body: "{}",
      },
    );
    if (!ack.ok) throw Error("Retry acknowledgement");
  }
  return active === true;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response(null, { status: 405 });
  const auth = req.headers.get("authorization") ?? "";
  if (!auth.startsWith("Bearer ")) return new Response(null, { status: 401 });
  try {
    // Only the project scheduler can request a reconciliation batch.
    if (role && auth === "Bearer " + role) {
      const { data, error } = await db.from("play_receipts").select(
        "token,owner_id",
      )
        .gt("retry_until", new Date().toISOString()).lt(
          "checked_at",
          new Date(Date.now() - 300000).toISOString(),
        )
        .order("checked_at").limit(50);
      if (error) throw error;
      if (!data.length) return Response.json({ checked: 0 });
      const bearer = await accessToken();
      let failures = 0;
      for (let i = 0; i < data.length; i += 5) {
        const results = await Promise.allSettled(
          data.slice(i, i + 5).map((r) => verify(r.token, r.owner_id, bearer)),
        );
        failures += results.filter((r) => r.status === "rejected").length;
      }
      return Response.json({ checked: data.length, failures }, {
        status: failures ? 503 : 200,
      });
    }
    const { data: { user }, error } = await db.auth.getUser(auth.slice(7));
    if (error || !user) return new Response(null, { status: 401 });
    const { token } = await req.json();
    if (typeof token !== "string" || !token || token.length > 4096) {
      return new Response(null, { status: 400 });
    }
    return Response.json({
      active: await verify(token, user.id, await accessToken()),
    });
  } catch {
    return Response.json({
      error: "Play verification unavailable. Restore purchases to retry.",
    }, { status: 503 });
  }
});
