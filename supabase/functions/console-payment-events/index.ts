import {
  createClient,
  type SupabaseClient,
} from "npm:@supabase/supabase-js@2.49.8";

type GatewayConfig = {
  provider: "cashfree" | "razorpay";
  mode: "sandbox" | "live";
  keyId: string;
  apiSecret: string;
  webhookSecret: string;
};

async function getGatewayConfig(
  db: SupabaseClient,
  provider?: string,
): Promise<GatewayConfig> {
  const { data, error } = await db.rpc("billing_gateway_config", {
    gateway_provider: provider ?? null,
  });
  if (error) throw new Error("Payment configuration is unavailable");
  if (data) return data as GatewayConfig;

  const legacy = provider ?? Deno.env.get("BILLING_PROVIDER");
  if (legacy !== "cashfree" && legacy !== "razorpay") {
    throw new Error("Select a payment gateway in Admin");
  }
  const mode = Deno.env.get("BILLING_MODE") === "live" ? "live" : "sandbox";
  const cashfree = legacy === "cashfree";
  const apiSecret = cashfree
    ? (Deno.env.get("CASHFREE_SECRET") ?? "")
    : (Deno.env.get("RAZORPAY_KEY_SECRET") ?? Deno.env.get("RAZORPAY_SECRET") ?? "");
  const keyId =
    Deno.env.get(cashfree ? "CASHFREE_APP_ID" : "RAZORPAY_KEY_ID") ?? "";
  return {
    provider: legacy,
    mode,
    keyId,
    apiSecret,
    webhookSecret: cashfree
      ? apiSecret
      : (Deno.env.get("RAZORPAY_WEBHOOK_SECRET") ?? ""),
  };
}

function unixIso(seconds: unknown): string | null {
  const n = Number(seconds);
  if (!Number.isFinite(n) || n <= 0) return null;
  return new Date(n * 1000).toISOString();
}

function safeIso(raw: unknown): string | null {
  if (typeof raw !== "string" || !raw.trim()) return null;
  const parsed = Date.parse(raw);
  if (Number.isNaN(parsed)) return null;
  return new Date(parsed).toISOString();
}

function mapCashfreeSubStatus(raw: unknown): string {
  switch (String(raw ?? "").toUpperCase()) {
    case "ACTIVE":
      return "active";
    case "AUTHENTICATED":
    case "BANK_APPROVAL_PENDING":
      return "authenticated";
    case "ON_HOLD":
      return "past_due";
    case "PAUSED":
    case "CUSTOMER_PAUSED":
      return "paused";
    case "CUSTOMER_CANCELLED":
    case "MERCHANT_CANCELLED":
    case "CANCELLED":
      return "cancelled";
    case "COMPLETED":
      return "completed";
    case "EXPIRED":
      return "expired";
    default:
      return "created";
  }
}

function mapRazorpaySubStatus(raw: unknown): string {
  switch (String(raw ?? "").toLowerCase()) {
    case "authenticated":
      return "authenticated";
    case "active":
      return "active";
    case "pending":
    case "halted":
      return "past_due";
    case "paused":
      return "paused";
    case "cancelled":
      return "cancelled";
    case "completed":
      return "completed";
    case "expired":
      return "expired";
    default:
      return "created";
  }
}

// Deploy with --no-verify-jwt. Authentication here uses the gateway signature.
Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response(null, { status: 405 });
  const raw = await req.text();
  const cash = req.headers.has("x-webhook-signature");
  const provider = cash ? "cashfree" : "razorpay";
  const supplied = cash
    ? req.headers.get("x-webhook-signature")
    : req.headers.get("x-razorpay-signature");
  if (!supplied) return new Response(null, { status: 401 });

  const db = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  );

  let secret: string | undefined;
  try {
    const config = await getGatewayConfig(db, provider);
    secret = config.webhookSecret;
  } catch {
    return new Response(null, { status: 503 });
  }
  if (!secret) return new Response(null, { status: 401 });

  const enc = new TextEncoder();
  const key = await crypto.subtle.importKey(
    "raw",
    enc.encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["verify"],
  );
  try {
    const sig = cash
      ? Uint8Array.from(atob(supplied), (x) => x.charCodeAt(0))
      : Uint8Array.from(supplied.match(/../g) ?? [], (x) => parseInt(x, 16));
    const payload = cash
      ? (req.headers.get("x-webhook-timestamp") ?? "") + raw
      : raw;
    if (!(await crypto.subtle.verify("HMAC", key, sig, enc.encode(payload)))) {
      return new Response(null, { status: 401 });
    }
  } catch {
    return new Response(null, { status: 401 });
  }

  const event = JSON.parse(raw);

  // 1. Refund status events
  const refund = cash ? event.data?.refund : event.payload?.refund?.entity;
  if (refund) {
    const state = cash ? refund.refund_status : refund.status;
    const status = ["SUCCESS", "processed"].includes(state)
      ? "processed"
      : ["FAILED", "CANCELLED", "failed"].includes(state)
        ? "failed"
        : null;
    if (status) {
      const rid = cash ? refund.refund_id : refund.receipt;
      if (!rid || !/^[0-9a-f-]{36}$/i.test(rid)) {
        return new Response("Untracked refund");
      }
      const { error } = await db
        .from("billing_refunds")
        .update({ status, gateway_id: cash ? rid : refund.id })
        .eq("id", rid)
        .eq("status", "pending");
      if (error) return new Response(null, { status: 500 });
    }
    return new Response("OK");
  }

  // 2. Cashfree subscription events (2025-01-01 & 2023-08-01 schemas)
  if (cash) {
    const eventType = String(event.type ?? "").toUpperCase();
    const data = event.data ?? {};
    const subDetails = data.subscription_details ?? data.subscription ?? data;
    const gatewaySubId = subDetails?.subscription_id
      ? String(subDetails.subscription_id)
      : data.subscription_id
        ? String(data.subscription_id)
        : null;

    if (eventType.startsWith("SUBSCRIPTION_") && gatewaySubId) {
      const { data: sub, error: subErr } = await db
        .from("billing_subscriptions")
        .select("id, status, initial_amount_paise, recurring_amount_paise")
        .eq("provider", "cashfree")
        .eq("gateway_subscription_id", gatewaySubId)
        .maybeSingle();
      if (subErr || !sub) {
        return new Response("Subscription unavailable", { status: 503 });
      }

      const payDetails = data.payment_details ?? data;
      const nextSchedule = safeIso(
        subDetails?.next_schedule_date ?? data.next_schedule_date,
      );
      const cfSubStatus = subDetails?.subscription_status ?? subDetails?.cf_status;
      const mappedStatus = cfSubStatus
        ? mapCashfreeSubStatus(cfSubStatus)
        : "active";

      if (
        eventType === "SUBSCRIPTION_PAYMENT_SUCCESS" ||
        (payDetails?.payment_status === "SUCCESS" &&
          (payDetails?.cf_payment_id || payDetails?.payment_id))
      ) {
        const currency = payDetails.payment_currency ?? "INR";
        const paidPaise = Math.round(Number(payDetails.payment_amount) * 100);
        if (currency !== "INR" || !Number.isFinite(paidPaise) || paidPaise <= 0) {
          return new Response("Mismatch", { status: 400 });
        }
        const paymentKey = String(
          payDetails.cf_payment_id ?? payDetails.payment_id,
        );
        const { error: recErr } = await db.rpc(
          "billing_record_subscription_payment",
          {
            sub_key: sub.id,
            payment_key: paymentKey,
            paid_paise: paidPaise,
            cycle_start: safeIso(payDetails.payment_initiated_date),
            cycle_end: nextSchedule,
            next_charge: nextSchedule,
            gateway_invoice: null,
            new_status: mappedStatus === "created" ? "active" : mappedStatus,
          },
        );
        return new Response(recErr ? "Retry" : "OK", {
          status: recErr ? 500 : 200,
        });
      }

      if (
        eventType === "SUBSCRIPTION_PAYMENT_FAILED" ||
        eventType === "SUBSCRIPTION_PAYMENT_CANCELLED"
      ) {
        if (sub.status === "active" || sub.status === "authenticated") {
          await db.rpc("billing_update_subscription_state", {
            sub_key: sub.id,
            next_status: "past_due",
            next_charge: nextSchedule,
            period_end: null,
            mark_cancel_at_period_end: null,
          });
        }
        return new Response("OK");
      }

      if (
        eventType === "SUBSCRIPTION_STATUS_CHANGED" ||
        eventType === "SUBSCRIPTION_AUTH_STATUS"
      ) {
        await db.rpc("billing_update_subscription_state", {
          sub_key: sub.id,
          next_status: mappedStatus,
          next_charge: nextSchedule,
          period_end: null,
          mark_cancel_at_period_end:
            mappedStatus === "cancelled" || mappedStatus === "completed"
              ? true
              : null,
        });
        return new Response("OK");
      }

      return new Response("Ignored");
    }
  }

  // 3. Razorpay subscription lifecycle & recurring payment events
  if (!cash && event.payload?.subscription?.entity) {
    const subEntity = event.payload.subscription.entity;
    const payEntity = event.payload?.payment?.entity;
    const { data: sub, error: subErr } = await db
      .from("billing_subscriptions")
      .select("id")
      .eq("provider", "razorpay")
      .eq("gateway_subscription_id", subEntity.id)
      .maybeSingle();
    if (subErr || !sub) {
      return new Response("Subscription unavailable", { status: 503 });
    }

    const mappedStatus = mapRazorpaySubStatus(subEntity.status);
    const nextCharge = unixIso(subEntity.charge_at);
    const subPeriodEnd = unixIso(subEntity.current_end);
    const hasScheduledCancel = Boolean(
      subEntity.has_scheduled_changes ||
        subEntity.ended_at ||
        mappedStatus === "cancelled",
    );

    if (payEntity?.status === "captured" && payEntity?.currency === "INR") {
      const startIso = unixIso(
        subEntity.current_start ?? payEntity.created_at,
      );
      const endIso = unixIso(
        subEntity.current_end ?? subEntity.start_at ?? subEntity.charge_at,
      );
      const { error: recErr } = await db.rpc(
        "billing_record_subscription_payment",
        {
          sub_key: sub.id,
          payment_key: String(payEntity.id),
          paid_paise: Number(payEntity.amount),
          cycle_start: startIso,
          cycle_end: endIso,
          next_charge: nextCharge,
          gateway_invoice: payEntity.invoice_id
            ? String(payEntity.invoice_id)
            : null,
          new_status: mappedStatus === "created" ? "active" : mappedStatus,
        },
      );
      if (recErr) return new Response("Retry", { status: 500 });
    }

    if (mappedStatus !== "created") {
      await db.rpc("billing_update_subscription_state", {
        sub_key: sub.id,
        next_status: mappedStatus,
        next_charge: nextCharge,
        period_end: subPeriodEnd,
        mark_cancel_at_period_end: hasScheduledCancel ? true : null,
      });
    }
    return new Response("OK");
  }

  // 4. Legacy / one-time order payment capture events
  const payment = cash ? event.data?.payment : event.payload?.payment?.entity;
  if (
    !payment ||
    (cash
      ? payment.payment_status !== "SUCCESS"
      : payment.status !== "captured")
  ) {
    return new Response("Ignored");
  }
  const orderId = cash ? event.data?.order?.order_id : payment.order_id;
  if (!orderId) return new Response("Ignored");

  const { data: o, error } = await db
    .from("billing_orders")
    .select("id,amount_paise")
    .eq("provider", provider)
    .eq("gateway_order", orderId)
    .maybeSingle();
  if (error || !o) return new Response("Order unavailable", { status: 503 });
  const amount = cash
    ? Math.round(payment.payment_amount * 100)
    : payment.amount;
  if (
    (cash ? payment.payment_currency : payment.currency) !== "INR" ||
    amount !== o.amount_paise
  ) {
    return new Response("Mismatch", { status: 400 });
  }
  const { error: save } = await db.rpc("billing_capture", {
    order_key: o.id,
    payment_key: String(cash ? payment.cf_payment_id : payment.id),
    paid_paise: amount,
  });
  return new Response(save ? "Retry" : "OK", { status: save ? 500 : 200 });
});
