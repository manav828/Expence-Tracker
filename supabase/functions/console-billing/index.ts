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

class CheckoutPausedError extends Error {
  constructor() {
    super("New payments are currently paused.");
  }
}

async function getGatewayConfig(
  db: SupabaseClient,
  provider?: string,
): Promise<GatewayConfig> {
  const { data, error } = await db.rpc("billing_gateway_config", {
    gateway_provider: provider ?? null,
  });
  if (error) throw new Error("Payment configuration is unavailable");
  if (data?.paused === true) throw new CheckoutPausedError();
  if (data) return data as GatewayConfig;

  // Preserve existing deployments until their owner saves credentials in Admin.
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

const env = (name: string) => {
  const value = Deno.env.get(name);
  if (!value) throw new Error("Missing configuration: " + name);
  return value;
};

const headers = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Access-Control-Allow-Headers":
    "authorization, apikey, content-type, x-client-info",
  "Content-Type": "application/json",
};

class GatewayHttpError extends Error {
  status: number;
  constructor(status: number, message: string) {
    super(message);
    this.status = status;
  }
}

async function verifyRazorpaySignature(
  orderId: string,
  paymentId: string,
  signature: string,
  secret: string,
): Promise<boolean> {
  const encoder = new TextEncoder();
  const key = await crypto.subtle.importKey(
    "raw", encoder.encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["verify"],
  );
  const bytes = Uint8Array.from(
    signature.match(/../g) ?? [],
    (byte) => Number.parseInt(byte, 16),
  );
  return crypto.subtle.verify("HMAC", key, bytes, encoder.encode(orderId + "|" + paymentId));
}

async function gateway(
  config: GatewayConfig,
  path: string,
  body?: object,
  key?: string,
  cashfreeApiVersion = "2023-08-01",
) {
  if (!config.keyId || !config.apiSecret) {
    throw new Error("Payment gateway credentials are missing");
  }
  const cash = config.provider === "cashfree";
  const root = cash
    ? config.mode === "sandbox"
      ? "https://sandbox.cashfree.com/pg"
      : "https://api.cashfree.com/pg"
    : "https://api.razorpay.com/v1";
  const auth: Record<string, string> = cash
    ? {
        "x-api-version": cashfreeApiVersion,
        "x-client-id": config.keyId,
        "x-client-secret": config.apiSecret,
      }
    : {
        Authorization: "Basic " + btoa(config.keyId + ":" + config.apiSecret),
      };
  if (key) auth[cash ? "x-idempotency-key" : "X-Refund-Idempotency"] = key;
  const res = await fetch(root + path, {
    method: body ? "POST" : "GET",
    headers: { ...auth, "Content-Type": "application/json" },
    body: body ? JSON.stringify(body) : undefined,
  });
  if (!res.ok) {
    // Record only gateway classifications. Error text and payloads may contain
    // customer details or payment identifiers.
    const failure = await res.json().catch(() => null);
    const details = failure?.error ?? failure;
    const safeCode = (value: unknown) =>
      typeof value === "string" && /^[a-zA-Z][a-zA-Z_]{0,79}$/.test(value)
        ? value
        : undefined;
    console.error("Payment gateway rejected request", {
      provider: config.provider,
      mode: config.mode,
      operation: (body ? "POST " : "GET ") + path.split("/").slice(0, 2).join("/"),
      status: res.status,
      code: safeCode(details?.code),
      type: safeCode(details?.type),
      reason: safeCode(details?.reason),
      field: typeof details?.field === "string" && /^[a-zA-Z_][a-zA-Z_.]{0,99}$/.test(details.field)
        ? details.field
        : undefined,
    });
    throw new GatewayHttpError(
      res.status,
      "Gateway request unsuccessful (" +
        res.status +
        "). Check the transaction before retrying.",
    );
  }
  return await res.json();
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

function addMonthsUnix(baseDate: Date, months: number): number {
  const next = new Date(baseDate.getTime());
  next.setUTCMonth(next.getUTCMonth() + months);
  return Math.floor(next.getTime() / 1000);
}

function sanitizeReturnUrl(raw: unknown, subId: string): string | undefined {
  if (typeof raw !== "string" || !/^https?:\/\//i.test(raw.trim())) {
    return undefined;
  }
  try {
    const url = new URL(raw.trim());
    url.searchParams.set("sub", subId);
    return url.toString();
  } catch {
    return undefined;
  }
}

function planLabel(kind: string, term: string, seatCount: number): string {
  if (kind === "family") {
    return `ExpenCircle Family Yearly (+${seatCount} ${seatCount === 1 ? "seat" : "seats"})`;
  }
  return term === "yearly"
    ? "ExpenCircle Personal Yearly"
    : "ExpenCircle Personal Monthly";
}

async function ensureGatewayPlan(
  db: SupabaseClient,
  config: GatewayConfig,
  params: {
    term: string;
    kind: string;
    seatCount: number;
    recurringPaise: number;
  },
): Promise<string> {
  const { data: existing } = await db
    .from("billing_gateway_plans")
    .select("gateway_plan_id")
    .eq("provider", config.provider)
    .eq("mode", config.mode)
    .eq("term", params.term)
    .eq("plan_kind", params.kind)
    .eq("seat_count", params.seatCount)
    .eq("amount_paise", params.recurringPaise)
    .maybeSingle();

  if (existing?.gateway_plan_id) {
    return existing.gateway_plan_id;
  }

  const label = planLabel(params.kind, params.term, params.seatCount);
  let gatewayPlanId: string;

  if (config.provider === "cashfree") {
    gatewayPlanId =
      `ec_${params.kind}_${params.term}_s${params.seatCount}_p${params.recurringPaise}_${config.mode === "live" ? "l" : "s"}`;
    const amountInr = Number((params.recurringPaise / 100).toFixed(2));
    try {
      await gateway(
        config,
        "/plans",
        {
          plan_id: gatewayPlanId,
          plan_name: label,
          plan_type: "PERIODIC",
          plan_currency: "INR",
          plan_recurring_amount: amountInr,
          plan_max_amount: amountInr,
          plan_max_cycles: params.term === "yearly" ? 10 : 120,
          plan_intervals: 1,
          plan_interval_type: params.term === "yearly" ? "YEAR" : "MONTH",
          plan_note: `${label} recurring membership`,
        },
        undefined,
        "2025-01-01",
      );
    } catch (err) {
      if (!(err instanceof GatewayHttpError && err.status === 409)) {
        throw err;
      }
    }
  } else {
    const rzpPlan = await gateway(config, "/plans", {
      period: params.term === "yearly" ? "yearly" : "monthly",
      interval: 1,
      item: {
        name: label,
        amount: params.recurringPaise,
        currency: "INR",
        description: `${label} auto-renewing membership`,
      },
      notes: {
        plan_kind: params.kind,
        term: params.term,
        seat_count: String(params.seatCount),
      },
    });
    gatewayPlanId = rzpPlan.id;
  }

  await db.from("billing_gateway_plans").upsert(
    {
      provider: config.provider,
      mode: config.mode,
      term: params.term,
      plan_kind: params.kind,
      seat_count: params.seatCount,
      amount_paise: params.recurringPaise,
      gateway_plan_id: gatewayPlanId,
    },
    {
      onConflict: "provider,mode,term,plan_kind,seat_count,amount_paise",
    },
  );

  return gatewayPlanId;
}

async function verifySubscriptionWithGateway(
  db: SupabaseClient,
  sub: Record<string, any>,
) {
  if (!sub.gateway_subscription_id) {
    return {
      status: sub.status,
      paidCycles: sub.paid_cycles ?? 0,
      cancelAtPeriodEnd: Boolean(sub.cancel_at_period_end),
    };
  }
  const config = await getGatewayConfig(db, sub.provider);

  if (sub.provider === "cashfree") {
    const cfSub = await gateway(
      config,
      "/subscriptions/" + encodeURIComponent(sub.gateway_subscription_id),
      undefined,
      undefined,
      "2025-01-01",
    );
    const cfPayments = await gateway(
      config,
      "/subscriptions/" +
        encodeURIComponent(sub.gateway_subscription_id) +
        "/payments",
      undefined,
      undefined,
      "2025-01-01",
    );

    const mappedStatus = mapCashfreeSubStatus(
      cfSub.subscription_status ?? cfSub.cf_status,
    );
    const nextSchedule = safeIso(cfSub.next_schedule_date);
    const payments = (
      Array.isArray(cfPayments) ? cfPayments : cfPayments?.payments ?? []
    )
      .slice()
      .sort((a: any, b: any) => {
        const ta = Date.parse(a?.payment_initiated_date ?? "") || 0;
        const tb = Date.parse(b?.payment_initiated_date ?? "") || 0;
        return ta - tb;
      });

    for (const p of payments) {
      const currency = p?.payment_currency ?? "INR";
      if (p?.payment_status !== "SUCCESS" || currency !== "INR") continue;
      const paidPaise = Math.round(Number(p.payment_amount) * 100);
      if (!Number.isFinite(paidPaise) || paidPaise <= 0) continue;
      const paymentKey = String(p.cf_payment_id ?? p.payment_id ?? "");
      if (!paymentKey) continue;

      const effectiveStatus =
        mappedStatus === "created" ? "active" : mappedStatus;
      await db.rpc("billing_record_subscription_payment", {
        sub_key: sub.id,
        payment_key: paymentKey,
        paid_paise: paidPaise,
        cycle_start: safeIso(p.payment_initiated_date),
        cycle_end: nextSchedule,
        next_charge: nextSchedule,
        gateway_invoice: null,
        new_status: effectiveStatus,
      });
    }

    if (mappedStatus !== "created") {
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
    }
  } else {
    const rzpSub = await gateway(
      config,
      "/subscriptions/" + encodeURIComponent(sub.gateway_subscription_id),
    );
    const rzpInvoices = await gateway(
      config,
      "/invoices?subscription_id=" +
        encodeURIComponent(sub.gateway_subscription_id),
    );

    const mappedStatus = mapRazorpaySubStatus(rzpSub.status);
    const nextCharge = unixIso(rzpSub.charge_at);
    const subPeriodEnd = unixIso(rzpSub.current_end);
    const hasScheduledCancel = Boolean(
      rzpSub.has_scheduled_changes ||
        rzpSub.ended_at ||
        mappedStatus === "cancelled",
    );

    const invoices = (Array.isArray(rzpInvoices?.items) ? rzpInvoices.items : [])
      .slice()
      .reverse();

    for (const inv of invoices) {
      if (inv?.status !== "paid" || !inv?.payment_id || inv?.currency !== "INR") {
        continue;
      }
      const paidPaise = Number(inv.amount_paid ?? inv.amount);
      if (!Number.isFinite(paidPaise) || paidPaise <= 0) continue;
      const startIso = unixIso(inv.billing_start ?? inv.paid_at ?? inv.created_at);
      const endIso = unixIso(
        inv.billing_end ?? rzpSub.current_end ?? rzpSub.start_at ?? rzpSub.charge_at,
      );
      await db.rpc("billing_record_subscription_payment", {
        sub_key: sub.id,
        payment_key: String(inv.payment_id),
        paid_paise: paidPaise,
        cycle_start: startIso,
        cycle_end: endIso,
        next_charge: nextCharge,
        gateway_invoice: inv.id ? String(inv.id) : null,
        new_status: mappedStatus === "created" ? "active" : mappedStatus,
      });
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
  }

  const { data: latest } = await db
    .from("billing_subscriptions")
    .select("status, paid_cycles, cancel_at_period_end, current_period_end")
    .eq("id", sub.id)
    .single();

  return {
    status: latest?.status ?? sub.status,
    paidCycles: latest?.paid_cycles ?? sub.paid_cycles ?? 0,
    cancelAtPeriodEnd: Boolean(latest?.cancel_at_period_end),
    currentPeriodEnd: latest?.current_period_end ?? null,
  };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers });
  const reply = (value: object, status = 200) =>
    new Response(JSON.stringify(value), { status, headers });
  if (req.method !== "POST") return reply({ error: "Method not allowed" }, 405);
  let standardCheckout = false;
  try {
    const url = env("SUPABASE_URL");
    const userDb = createClient(url, env("SUPABASE_ANON_KEY"), {
      global: {
        headers: { Authorization: req.headers.get("authorization") ?? "" },
      },
    });
    const {
      data: { user },
    } = await userDb.auth.getUser(
      (req.headers.get("authorization") ?? "").replace(/^Bearer /i, ""),
    );
    if (!user) return reply({ error: "Sign in required" }, 401);

    const db = createClient(url, env("SUPABASE_SERVICE_ROLE_KEY"));
    const input = await req.json().catch(() => null);
    if (!input || typeof input.action !== "string") {
      return reply({ error: "Invalid billing request" }, 400);
    }
    standardCheckout = input.action === "create_order" || input.action === "verify_payment";

    if (input.action === "create_order") {
      const { amount, currency, term } = input;
      if (
        !Number.isInteger(amount) || amount < 100 || amount > 2147483647 ||
        currency !== "INR" || (term !== "monthly" && term !== "yearly")
      ) {
        return reply({ error: "Choose a valid Personal plan in INR (minimum ₹1)." }, 400);
      }
      const config = await getGatewayConfig(db);
      if (config.provider !== "razorpay") {
        return reply({ error: "Razorpay checkout is currently unavailable." }, 409);
      }
      if (!config.apiSecret || !config.keyId.startsWith(config.mode === "sandbox" ? "rzp_test_" : "rzp_live_")) {
        return reply({ error: "Razorpay credentials do not match the checkout environment." }, 500);
      }

      // The existing RPC checks the current server price and whether checkout is enabled.
      const { data: order, error } = await db.rpc("membership_begin_order", {
        buyer: user.id,
        gateway: "razorpay",
        billing_term: term,
        kind: "personal",
        invite_emails: [],
        use_reward: false,
        expected_amount: amount,
      });
      if (error) {
        if (["PGRST202", "42883"].includes(error.code)) {
          return reply({ error: "Order checkout is temporarily unavailable." }, 503);
        }
        return reply({ error: error.message }, 409);
      }
      const created = await gateway(config, "/orders", {
        amount: order.amount_paise,
        currency: "INR",
        receipt: order.id,
      });
      if (
        typeof created.id !== "string" || !created.id.startsWith("order_") ||
        created.amount !== order.amount_paise || created.currency !== "INR"
      ) {
        return reply({ error: "Razorpay returned an invalid order." }, 500);
      }
      const { error: save } = await db.from("billing_orders")
        .update({ gateway_order: created.id }).eq("id", order.id);
      if (save) return reply({ error: "Could not save the payment order." }, 500);
      return reply({
        provider: "razorpay",
        key: config.keyId,
        orderId: order.id,
        order_id: created.id,
        amount: created.amount,
        currency: created.currency,
      });
    }

    if (input.action === "verify_payment") {
      const { order, razorpay_order_id, razorpay_payment_id, razorpay_signature } = input;
      if (
        typeof order !== "string" || !/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i.test(order) ||
        typeof razorpay_order_id !== "string" || !/^order_[a-zA-Z0-9]+$/.test(razorpay_order_id) ||
        typeof razorpay_payment_id !== "string" || !/^pay_[a-zA-Z0-9]+$/.test(razorpay_payment_id) ||
        typeof razorpay_signature !== "string" || !/^[a-f0-9]{64}$/i.test(razorpay_signature)
      ) {
        return reply({ error: "Complete Razorpay payment details are required." }, 400);
      }
      const { data: saved, error } = await db.from("billing_orders")
        .select("gateway_order, amount_paise, payment_id, status")
        .eq("id", order).eq("user_id", user.id).eq("provider", "razorpay")
        .is("subscription_id", null).maybeSingle();
      if (error) return reply({ error: "Could not load the payment order." }, 500);
      if (!saved) return reply({ error: "Order unavailable." }, 404);
      if (saved.gateway_order !== razorpay_order_id) {
        return reply({ error: "Payment order does not match." }, 400);
      }
      const config = await getGatewayConfig(db, "razorpay");
      if (!config.apiSecret) return reply({ error: "Payment configuration is unavailable." }, 500);
      if (!await verifyRazorpaySignature(saved.gateway_order, razorpay_payment_id, razorpay_signature, config.apiSecret)) {
        return reply({ error: "Payment signature did not match." }, 400);
      }
      if (saved.status === "paid") {
        return saved.payment_id === razorpay_payment_id
          ? reply({ status: "paid" })
          : reply({ error: "Order is already paid." }, 409);
      }
      const payment = await gateway(config, "/payments/" + encodeURIComponent(razorpay_payment_id));
      if (
        payment.id !== razorpay_payment_id || payment.order_id !== saved.gateway_order ||
        payment.currency !== "INR" || payment.amount !== saved.amount_paise
      ) {
        return reply({ error: "Payment details do not match the order." }, 400);
      }
      if (payment.status !== "captured") return reply({ status: "pending" });
      const { error: capture } = await db.rpc("billing_capture", {
        order_key: order,
        payment_key: razorpay_payment_id,
        paid_paise: saved.amount_paise,
      });
      if (capture) return reply({ error: "Could not record payment. Check Payment history." }, 500);
      return reply({ status: "paid" });
    }
    const owner = (await userDb.rpc("console_owner")).data === true;

    if (input.action === "checkout" || input.action === "checkout_options") {
      const { data: settings, error: settingsError } = await db
        .from("billing_settings")
        .select("enabled")
        .eq("id", true)
        .single();
      if (settingsError || !settings.enabled) {
        return reply({ error: "Membership checkout is currently closed" }, 409);
      }

      const config = await getGatewayConfig(db);
      const provider = config.provider;
      const accountPhone = user.phone_confirmed_at
        ? (user.phone ?? "").trim().replace(/^\+?91(?=\d{10}$)/, "")
        : "";
      const hasBillingPhone = /^\d{10}$/.test(accountPhone);
      if (input.action === "checkout_options") {
        return reply({
          provider,
          requiresPhone: provider === "cashfree" && !hasBillingPhone,
          usesAccountPhone: provider === "cashfree" && hasBillingPhone,
          mode: config.mode,
          recurring: true,
          oneTimePersonal: provider === "razorpay",
          familySeatCheckout: true,
        });
      }

      if (input.provider && input.provider !== provider) {
        return reply(
          {
            error:
              "The payment provider changed. Close this review and choose your plan again.",
          },
          409,
        );
      }
      const billingPhone = typeof input.phone === "string" && input.phone.trim()
        ? input.phone.trim()
        : accountPhone;
      if (provider === "cashfree" && !/^\d{10}$/.test(billingPhone)) {
        throw new Error("Enter a 10-digit phone number for Cashfree checkout");
      }

      const term = input.term;
      if (term !== "monthly" && term !== "yearly") {
        return reply({ error: "Choose a valid plan" }, 400);
      }
      const { data: price, error: priceError } = await db
        .from("plus_prices")
        .select("amount_paise")
        .eq("term", term)
        .single();
      if (priceError) throw priceError;

      const kind = input.kind ?? "personal";
      const inviteEmails = Array.isArray(input.inviteEmails)
        ? input.inviteEmails
        : [];
      const seatCheckout = kind === "family" && input.extraSeats !== undefined;
      const extraSeats = input.extraSeats;
      if (seatCheckout && (!Number.isInteger(extraSeats) || extraSeats < 1 || extraSeats > 4)) {
        return reply({error: "Choose one to four extra seats"}, 400);
      }
      let fallbackRecurring = price.amount_paise;
      if (kind === "family") {
        const { data: familyPrice, error: familyPriceError } = await db.rpc(
          "family_checkout_price",
          { extra_seats: seatCheckout ? extraSeats : inviteEmails.length },
        );
        if (familyPriceError) throw familyPriceError;
        fallbackRecurring = familyPrice;
      }
      const common = {
        buyer: user.id,
        gateway: provider,
        gateway_mode: config.mode,
        billing_term: term,
        expected_initial: input.expectedAmount ?? fallbackRecurring,
        expected_recurring: input.expectedRecurring ?? fallbackRecurring,
      };
      const { data: begun, error: beginError } = seatCheckout
        ? await db.rpc("membership_begin_family_subscription", {...common, extra_seats: extraSeats})
        : await db.rpc("membership_begin_subscription", {
          ...common, kind, invite_emails: inviteEmails, use_reward: input.useReward === true,
        });
      if (beginError) {
        if (seatCheckout && ["PGRST202", "42883"].includes(beginError.code)) {
          console.error("Family seat checkout database migration unavailable", beginError.code);
          return reply({ error: "Family checkout is temporarily unavailable. Please try again later." }, 503);
        }
        return reply({ error: beginError.message }, 409);
      }

      const sub = begun.subscription;
      const order = begun.order;

      if (sub.gateway_subscription_id && sub.gateway_session_id) {
        return reply(
          provider === "cashfree"
            ? {
                mode: "subscription",
                provider: "cashfree",
                id: sub.id,
                orderId: order.id,
                subsSessionId: sub.gateway_session_id,
                gatewayMode:
                  config.mode === "sandbox" ? "sandbox" : "production",
                subscriptionId: sub.gateway_subscription_id,
              }
            : {
                mode: "subscription",
                provider: "razorpay",
                id: sub.id,
                orderId: order.id,
                key: config.keyId,
                subscriptionId: sub.gateway_subscription_id,
              },
        );
      }

      const gatewayPlanId = await ensureGatewayPlan(db, config, {
        term: sub.term,
        kind: sub.plan_kind,
        seatCount: sub.seat_count,
        recurringPaise: sub.recurring_amount_paise,
      });

      let gatewaySubscriptionId: string;
      let gatewaySessionId: string;
      let checkoutPayload: object;

      if (provider === "cashfree") {
        const returnUrl = sanitizeReturnUrl(input.returnUrl, sub.id);
        const expiryIso = new Date(
          Date.now() + 11 * 365 * 86400 * 1000,
        ).toISOString();
        const customerName =
          String(
            user.user_metadata?.full_name ??
              user.email?.split("@")[0] ??
              "ExpenCircle Member",
          ).slice(0, 80) || "ExpenCircle Member";

        const cfSub = await gateway(
          config,
          "/subscriptions",
          {
            subscription_id: sub.id,
            customer_details: {
              customer_name: customerName,
              customer_email: user.email ?? "member@expencircle.app",
              customer_phone: billingPhone,
            },
            plan_details: {
              plan_id: gatewayPlanId,
            },
            authorization_details: {
              authorization_amount: Number(
                (sub.initial_amount_paise / 100).toFixed(2),
              ),
              authorization_amount_refund: false,
              // The first membership payment is collected during authorization.
              // Cashfree only accepts zero-amount authorization for eNACH.
              payment_methods: ["upi", "card"],
            },
            subscription_expiry_time: expiryIso,
            ...(returnUrl
              ? { subscription_meta: { return_url: returnUrl } }
              : {}),
          },
          undefined,
          "2025-01-01",
        );

        gatewaySubscriptionId = String(cfSub.subscription_id ?? sub.id);
        gatewaySessionId = String(
          cfSub.subscription_session_id ?? cfSub.subs_session_id ?? "",
        );
        if (!gatewaySessionId) {
          throw new Error("Cashfree subscription session unavailable");
        }
        checkoutPayload = {
          subsSessionId: gatewaySessionId,
          gatewayMode: config.mode === "sandbox" ? "sandbox" : "production",
          subscriptionId: gatewaySubscriptionId,
        };
      } else {
        const subBody: Record<string, unknown> = {
          plan_id: gatewayPlanId,
          total_count: sub.term === "yearly" ? 10 : 120,
          quantity: 1,
          customer_notify: 1,
          notes: {
            app_subscription_id: sub.id,
            user_id: user.id,
            plan_kind: sub.plan_kind,
            term: sub.term,
          },
        };

        if (sub.trial_discount) {
          subBody.start_at = addMonthsUnix(new Date(), 1);
          subBody.addons = [
            {
              item: {
                name: "First month of ExpenCircle Personal (10% off)",
                amount: sub.initial_amount_paise,
                currency: "INR",
              },
            },
          ];
        }

        const rzpSub = await gateway(config, "/subscriptions", subBody);
        gatewaySubscriptionId = String(rzpSub.id);
        gatewaySessionId = String(rzpSub.short_url ?? rzpSub.id);
        checkoutPayload = {
          key: config.keyId,
          subscriptionId: gatewaySubscriptionId,
        };
      }

      const { error: subSaveError } = await db
        .from("billing_subscriptions")
        .update({
          gateway_plan_id: gatewayPlanId,
          gateway_subscription_id: gatewaySubscriptionId,
          gateway_session_id: gatewaySessionId,
        })
        .eq("id", sub.id);
      if (subSaveError) throw subSaveError;

      const { error: orderSaveError } = await db
        .from("billing_orders")
        .update({ gateway_order: "sub:" + gatewaySubscriptionId })
        .eq("id", order.id);
      if (orderSaveError) throw orderSaveError;

      return reply({
        mode: "subscription",
        provider,
        id: sub.id,
        orderId: order.id,
        ...checkoutPayload,
      });
    }

    if (
      input.action === "verify_subscription" ||
      input.action === "cancel_subscription"
    ) {
      const { data: sub, error: subErr } = await db
        .from("billing_subscriptions")
        .select()
        .eq("id", input.subscription)
        .single();
      if (subErr || (!owner && sub.user_id !== user.id)) {
        return reply({ error: "Subscription unavailable" }, 404);
      }

      if (input.action === "verify_subscription") {
        const result = await verifySubscriptionWithGateway(db, sub);
        return reply(result);
      }

      // Cancel subscription (customer or owner)
      if (!sub.gateway_subscription_id) {
        return reply({ error: "Subscription has no gateway reference" }, 409);
      }
      if (["cancelled", "completed", "expired"].includes(sub.status)) {
        return reply({
          status: sub.status,
          cancelAtPeriodEnd: true,
        });
      }

      const config = await getGatewayConfig(db, sub.provider);
      if (sub.provider === "cashfree") {
        await gateway(
          config,
          "/subscriptions/" +
            encodeURIComponent(sub.gateway_subscription_id) +
            "/manage",
          { action: "CANCEL" },
          undefined,
          "2025-01-01",
        );
        await db.rpc("billing_update_subscription_state", {
          sub_key: sub.id,
          next_status: "cancelled",
          next_charge: null,
          period_end: null,
          mark_cancel_at_period_end: true,
        });
      } else {
        const immediate = sub.status === "created";
        const rzpRes = await gateway(
          config,
          "/subscriptions/" +
            encodeURIComponent(sub.gateway_subscription_id) +
            "/cancel",
          { cancel_at_cycle_end: immediate ? 0 : 1 },
        );
        const mapped = mapRazorpaySubStatus(rzpRes.status);
        await db.rpc("billing_update_subscription_state", {
          sub_key: sub.id,
          next_status: immediate ? "cancelled" : mapped,
          next_charge: null,
          period_end: unixIso(rzpRes.current_end),
          mark_cancel_at_period_end: true,
        });
      }

      if (owner) {
        await userDb.rpc("console_audit_subscription_cancel", {
          sub_key: sub.id,
          note: typeof input.reason === "string" ? input.reason : null,
        });
      }

      const { data: updated } = await db
        .from("billing_subscriptions")
        .select("status, cancel_at_period_end, current_period_end")
        .eq("id", sub.id)
        .single();

      return reply({
        status: updated?.status ?? "cancelled",
        cancelAtPeriodEnd: Boolean(updated?.cancel_at_period_end),
        currentPeriodEnd: updated?.current_period_end ?? null,
      });
    }

    const { data: o, error } = await db
      .from("billing_orders")
      .select()
      .eq("id", input.order)
      .single();
    if (error || (!owner && o.user_id !== user.id)) {
      return reply({ error: "Order unavailable" }, 404);
    }

    if (o.provider === "google_play") {
      return reply({ error: "Manage this order through Google Play." }, 409);
    }
    if (input.action === "verify") {
      if (o.status === "paid") return reply({ status: "paid" });
      if (o.subscription_id) {
        const { data: sub } = await db
          .from("billing_subscriptions")
          .select()
          .eq("id", o.subscription_id)
          .single();
        if (sub) {
          await verifySubscriptionWithGateway(db, sub);
          const { data: refreshedOrder } = await db
            .from("billing_orders")
            .select("status")
            .eq("id", o.id)
            .single();
          return reply({ status: refreshedOrder?.status ?? "pending" });
        }
      }
      if (!o.gateway_order) return reply({ status: "pending" });
      const cash = o.provider === "cashfree";
      const config = await getGatewayConfig(db, o.provider);
      const result = await gateway(
        config,
        "/orders/" + encodeURIComponent(o.gateway_order) + "/payments",
      );
      const payments = cash ? result : result.items;
      const payment = payments.find((p: any) =>
        cash
          ? p.payment_status === "SUCCESS" &&
            p.payment_currency === "INR" &&
            Math.round(p.payment_amount * 100) === o.amount_paise
          : p.status === "captured" &&
            p.currency === "INR" &&
            p.amount === o.amount_paise &&
            p.order_id === o.gateway_order,
      );
      if (!payment) return reply({ status: "pending" });
      const { error: save } = await db.rpc("billing_capture", {
        order_key: o.id,
        payment_key: String(cash ? payment.cf_payment_id : payment.id),
        paid_paise: o.amount_paise,
      });
      if (save) throw save;
      return reply({ status: "paid" });
    }

    if (!owner) return reply({ error: "Owner required" }, 403);
    const config = await getGatewayConfig(db, o.provider);
    const cash = o.provider === "cashfree";
    const path = cash
      ? "/orders/" + o.gateway_order + "/refunds"
      : "/payments/" + o.payment_id + "/refund";

    if (input.action === "refund" || input.action === "retry_refund") {
      if (cash && (!o.gateway_order || String(o.gateway_order).startsWith("sub:"))) {
        return reply(
          {
            error:
              "Cashfree subscription cycle refunds should be processed from the Cashfree Subscriptions dashboard.",
          },
          409,
        );
      }
      let id, amount, reason;
      if (input.action === "refund") {
        const { data: reservedId, error: reserve } = await userDb.rpc(
          "console_reserve_refund",
          { order_key: o.id, paise: input.paise, note: input.reason },
        );
        if (reserve) throw reserve;
        id = reservedId;
        amount = input.paise;
        reason = input.reason;
      } else {
        const { data: r, error: refundErr } = await db
          .from("billing_refunds")
          .select()
          .eq("order_id", o.id)
          .eq("id", input.refund)
          .eq("status", "pending")
          .is("gateway_id", null)
          .single();
        if (refundErr) throw refundErr;
        id = r.id;
        amount = r.amount_paise;
        reason = r.reason;
      }
      const result = await gateway(
        config,
        path,
        cash
          ? {
              refund_amount: amount / 100,
              refund_id: id,
              refund_note: reason,
            }
          : { amount, receipt: id },
        id,
      );
      const { error: e } = await db
        .from("billing_refunds")
        .update({ gateway_id: cash ? id : result.id })
        .eq("id", id);
      if (e) throw e;
      return reply({ status: "pending", id });
    }

    if (input.action === "check_refund") {
      const { data: r, error: e } = await db
        .from("billing_refunds")
        .select()
        .eq("id", input.refund)
        .eq("order_id", o.id)
        .single();
      if (e) throw e;
      let result;
      if (cash) result = await gateway(config, path + "/" + r.id);
      else if (r.gateway_id)
        result = await gateway(config, "/refunds/" + r.gateway_id);
      else
        result = (
          await gateway(config, "/payments/" + o.payment_id + "/refunds")
        ).items.find((x: any) => x.receipt === r.id);
      if (!result) return reply({ status: "pending" });
      const state = cash ? result.refund_status : result.status;
      const status = ["SUCCESS", "processed"].includes(state)
        ? "processed"
        : ["FAILED", "CANCELLED", "failed"].includes(state)
          ? "failed"
          : "pending";
      const { error: save } = await db
        .from("billing_refunds")
        .update({ status, gateway_id: cash ? r.id : result.id })
        .eq("id", r.id)
        .eq("status", "pending");
      if (save) throw save;
      return reply({ status });
    }

    return reply({ error: "Unknown operation" }, 400);
  } catch (e) {
    return reply(
      {
        error:
          e instanceof Error
            ? e.message
            : "Unable to complete billing operation",
      },
      e instanceof CheckoutPausedError
        ? 409
        : standardCheckout || e instanceof GatewayHttpError
          ? 500
          : 400,
    );
  }
});
