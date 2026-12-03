import { renderReport, locationPreference } from "./reports.js";
import { renderMembership } from "./membership.js";
import { supabaseUrl, publicKey } from "./config.js";
const customer =
  location.pathname.startsWith("/membership") ||
  new URLSearchParams(location.search).get("view") === "membership";
const adminSessionKey = "expencircle-admin-session:" + supabaseUrl;
const $ = (s) => document.querySelector(s);
const content = $("#content"),
  dialog = $("dialog");
if (customer) {
  document.body.classList.add("membership-page");
  $(".sidebar").insertBefore($("#account"), $("#logout"));
  const back = el("a", "Back to app", "membership-back");
  back.href = "/app/";
  $(".sidebar").insertBefore(back, $("nav"));
}
let token = "",
  refreshToken = "",
  expires = 0,
  pendingRefresh = null,
  adminVerified = false,
  user = null,
  section = "",
  offset = 0,
  search = "",
  revision = 0;
const money = (p) =>
  new Intl.NumberFormat("en-IN", { style: "currency", currency: "INR" }).format(
    Number(p) / 100,
  );
const date = (v) =>
  v ? new Date(v).toLocaleString("en-IN", { timeZone: "Asia/Kolkata" }) : "—";
function el(tag, text, cls) {
  const n = document.createElement(tag);
  if (text != null) n.textContent = text;
  if (cls) n.className = cls;
  return n;
}
function notice(msg = "") {
  const n = $("#notice");
  n.textContent = msg;
  n.hidden = !msg;
}
async function request(path, body, method) {
  if (
    refreshToken &&
    Date.now() > expires - 60000 &&
    !path.startsWith("/auth/v1/token")
  ) {
    pendingRefresh ??= request("/auth/v1/token?grant_type=refresh_token", {
      refresh_token: refreshToken,
    })
      .then(session)
      .finally(() => {
        pendingRefresh = null;
      });
    await pendingRefresh;
  }
  const r = await fetch(supabaseUrl + path, {
    method: method || (body ? "POST" : "GET"),
    headers: {
      apikey: publicKey,
      Authorization: "Bearer " + (token || publicKey),
      "Content-Type": "application/json",
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  const raw = await r.text();
  const result = raw ? JSON.parse(raw) : null;
  if (!r.ok) {
    const error = Error(
      result?.message ||
        result?.msg ||
        result?.error_description ||
        result?.error ||
        "Request failed (" + r.status + ")",
    );
    error.code = result?.error_code;
    throw error;
  }
  return result;
}
const rpc = (name, args = {}) => request("/rest/v1/rpc/" + name, args);
const rows = (table, query = "") =>
  request("/rest/v1/" + table + "?select=*" + query);
const billing = (action, params) =>
  request("/functions/v1/console-billing", { action, ...params });
const action = (kind, item) => rpc("console_action", { kind, item });
function button(text, fn, cls) {
  const b = el("button", text, cls);
  b.type = "button";
  b.onclick = async () => {
    b.disabled = true;
    try {
      await fn();
    } catch (e) {
      notice(e.message);
    } finally {
      b.disabled = false;
    }
  };
  return b;
}
function table(head, data) {
  const wrap = el("div", null, "sheet");
  if (!data.length) {
    wrap.append(el("p", "No matching records.", "card"));
    return wrap;
  }
  const t = el("table"),
    h = el("tr");
  for (const s of head) h.append(el("th", s));
  t.createTHead().append(h);
  const body = t.createTBody();
  for (const row of data) {
    const tr = el("tr");
    for (const val of row) {
      const cell = el("td");
      if (val instanceof Node) cell.append(val);
      else {
        cell.textContent = val ?? "—";
        if (String(val ?? "").length > 42) cell.className = "wrap";
      }
      tr.append(cell);
    }
    body.append(tr);
  }
  wrap.append(t);
  return wrap;
}
function metric(title, value) {
  const c = el("div", null, "metric");
  c.append(el("span", title), el("b", value));
  return c;
}
function select(values, chosen, change) {
  const s = el("select");
  for (const x of values) {
    const o = el("option", x);
    o.value = x;
    s.append(o);
  }
  s.value = chosen;
  s.onchange = () => change(s.value);
  return s;
}
function form(title, fields, save, label = "Save", reload = true) {
  dialog.returnValue = "";
  dialog.querySelector("h2").textContent = title;
  $("#fields").replaceChildren();
  $("#formError").textContent = "";
  $("#submit").textContent = label;
  for (const [key, name, type, val] of fields) {
    const l = el("label", name);
    let i;
    if (Array.isArray(type)) i = select(type, val || type[0], () => {});
    else {
      i = el(type === "textarea" ? "textarea" : "input");
      if (type !== "textarea") i.type = type;
      if (type === "password") i.autocomplete = "new-password";
      i.value = val ?? "";
      if (type === "number") {
        i.min = ["fees", "deposit"].includes(key) ? "0" : "0.01";
        i.step = "0.01";
      }
    }
    i.name = key;
    i.required = true;
    l.append(i);
    $("#fields").append(l);
  }
  $("#editor").onsubmit = async (e) => {
    e.preventDefault();
    $("#submit").disabled = true;
    $("#cancel").disabled = true;
    try {
      await save(Object.fromEntries(new FormData(e.target)));
      if (dialog.open) dialog.close();
      if (reload) await refresh();
    } catch (err) {
      if (dialog.open) $("#formError").textContent = err.message;
      else notice(err.message);
    } finally {
      $("#submit").disabled = false;
      $("#cancel").disabled = false;
    }
  };
  dialog.showModal();
}
$("#cancel").onclick = () => dialog.close();
dialog.addEventListener("close", () => {
  for (const input of dialog.querySelectorAll('input[type="password"]')) {
    input.value = "";
  }
});
const localTime = (d) =>
  new Date(d.getTime() - d.getTimezoneOffset() * 60000)
    .toISOString()
    .slice(0, 16);
const future = (n) => localTime(new Date(Date.now() + n * 86400000));
function session(s) {
  token = s.access_token;
  refreshToken = s.refresh_token;
  expires = Date.now() + s.expires_in * 1000;
  if (adminVerified) storeAdminSession();
}
function storeAdminSession() {
  try {
    sessionStorage.setItem(
      adminSessionKey,
      JSON.stringify({ token, refreshToken, expires }),
    );
  } catch {
    // Sign-in still works if the browser disables session storage.
  }
}
function clearAdminSession() {
  adminVerified = false;
  token = "";
  refreshToken = "";
  expires = 0;
  try {
    sessionStorage.removeItem(adminSessionKey);
  } catch {
    // There is no saved session to clear if storage is unavailable.
  }
}
async function restoreAdminSession() {
  try {
    const saved = JSON.parse(sessionStorage.getItem(adminSessionKey) || "null");
    if (
      !saved ||
      typeof saved.token !== "string" ||
      !saved.token ||
      typeof saved.refreshToken !== "string" ||
      !saved.refreshToken ||
      !Number.isFinite(saved.expires)
    )
      return false;
    ({ token, refreshToken, expires } = saved);
    user = await request("/auth/v1/user");
    await enter();
    return true;
  } catch {
    clearAdminSession();
    return false;
  }
}
async function signin() {
  if (customer) {
    $("#title").textContent = "Membership";
    $("#eyebrow").textContent = "EXPENCIRCLE ACCOUNT";
    $("#description").textContent = "";
    const box = el("section", null, "card login");
    const link = el("a", "Open ExpenCircle", "primary");
    link.href = "/app/?login=1";
    box.append(
      el("h2", "Sign in to ExpenCircle"),
      el("p", "Sign in using the app, then open Membership in Settings."),
      link,
    );
    content.replaceChildren(box);
    return;
  }
  const box = el("form", null, "card login");
  const email = el("input"),
    pass = el("input");
  email.type = "email";
  email.autocomplete = "username";
  pass.type = "password";
  pass.autocomplete = "current-password";
  for (const [name, i] of [
    ["Account email", email],
    ["Password", pass],
  ]) {
    i.required = true;
    const l = el("label", name);
    l.append(i);
    box.append(l);
  }
  const submit = el("button", "Sign in", "primary");
  box.append(submit);
  if (!customer) {
    box.append(
      button("Forgot password?", async () => {
        if (!email.reportValidity()) return;
        const redirect = new URL("/admin", location.origin);
        const query = new URLSearchParams({ redirect_to: redirect.href });
        await request("/auth/v1/recover?" + query, {
          email: email.value.trim(),
        });
        notice(
          "If this address has an account, Supabase will send a reset link.",
        );
      }),
    );
  }
  $("#description").textContent = customer
    ? "Manage your ExpenCircle membership."
    : "Sign in to manage ExpenCircle.";
  content.replaceChildren(box);
  box.onsubmit = async (e) => {
    e.preventDefault();
    submit.disabled = true;
    notice();
    let stage = "Sign-in";
    try {
      const s = await request("/auth/v1/token?grant_type=password", {
        email: email.value.trim(),
        password: pass.value,
      });
      session(s);
      user = s.user;
      pass.value = "";
      if (customer) {
        await enter();
        return;
      }
      stage = "Admin access check";
      if (!(await rpc("console_is_listed")))
        throw Error("Add this account’s Supabase User UID to admin_owners.");

      const factors = user.factors || [];
      let factor = factors.find(
        (f) => f.factor_type === "totp" && f.status === "verified",
      );
      if (!factor) {
        stage = "Authenticator setup";
        factor = await request("/auth/v1/factors", {
          factor_type: "totp",
          friendly_name: "ExpenCircle " + Date.now(),
        });
      }
      const l = el("label", "Authenticator code"),
        code = el("input");
      code.inputMode = "numeric";
      code.autocomplete = "one-time-code";
      l.append(code);
      box.replaceChildren();
      if (factor.totp)
        box.append(
          el("p", "Add this setup key to your authenticator."),
          el("p", factor.totp.secret, "mono"),
        );
      box.append(
        l,
        button(
          "Verify",
          async () => {
            const ch = await request(
              "/auth/v1/factors/" + factor.id + "/challenge",
              {},
            );
            const v = await request(
              "/auth/v1/factors/" + factor.id + "/verify",
              { challenge_id: ch.id, code: code.value.trim() },
            );
            session(v);
            await enter();
          },
          "primary",
        ),
      );
      box.onsubmit = (e) => e.preventDefault();
    } catch (err) {
      if (err.code === "email_not_confirmed") {
        notice(
          "Sign-in: Confirm this account’s email in Supabase Authentication, then try again.",
        );
      } else {
        notice(stage + ": " + err.message);
      }
    } finally {
      submit.disabled = false;
    }
  };
}
const navigation = customer
  ? [["Account", ["Membership", "Support"]]]
  : [
      ["Business", ["Overview", "Sales report", "Geography"]],
      ["Management", ["Users", "Plans & pricing", "Messages", "Support"]],
      [
        "Finance",
        [
          "Subscriptions",
          "Payments",
          "Refunds",
          "Settlements",
          "Payment integration",
        ],
      ],
      ["Workspace", ["Activity", "Settings"]],
    ];
const pageDescriptions = {
  Overview: "Track collections, account growth and work that needs attention.",
  "Sales report": "Review payment performance across plans and gateways.",
  Geography: "See where new accounts and paid orders are coming from.",
  Users: "Find an account and manage its membership access.",
  "Plans & pricing": "Set the Plus price for new purchases.",
  Subscriptions:
    "Track active auto-renewing plans and recurring billing mandates.",
  Payments: "Review checkout and renewal cycle orders.",
  Refunds: "Follow customer refunds from request to completion.",
  Settlements:
    "Record deposits and gateway fees from your settlement statements.",
  "Payment integration":
    "Manage gateway credentials and the provider for new payments.",
  Messages: "Schedule and manage in-app announcements.",
  Support: "Track issues reported by customers.",
  Activity: "Review changes made by workspace administrators.",
  Settings: "Manage checkout availability and Plus access rules.",
};
async function navigate(page) {
  section = page;
  offset = 0;
  await refresh();
}
async function enter() {
  if (!customer) {
    if (!(await rpc("console_owner")))
      throw Error("Verified owner access required.");
    adminVerified = true;
    storeAdminSession();
  }
  $("#identity").textContent = user.email;
  $("#avatar").textContent = user.email?.slice(0, 1).toUpperCase() || "E";
  $("#account").hidden = false;
  $("#logout").hidden = false;
  document.body.classList.add("workspace-open");
  $("#workspace").textContent = customer ? "ACCOUNT" : "ADMIN WORKSPACE";
  $("nav").replaceChildren(
    ...navigation.map(([title, pages]) => {
      const group = el("div", null, "nav-group");
      group.append(
        el("span", title, "nav-caption"),
        ...pages.map((page) => {
          const link = button(page, () => navigate(page), "nav-link");
          link.dataset.page = page;
          return link;
        }),
      );
      return group;
    }),
  );
  await navigate(navigation[0][1][0]);
}
$("#logout").onclick = async () => {
  try {
    await request("/auth/v1/logout?scope=local", {});
  } finally {
    if (!customer) clearAdminSession();
    if (customer && !refreshToken)
      localStorage.removeItem(
        "sb-" + new URL(supabaseUrl).hostname.split(".")[0] + "-auth-token",
      );
    location.reload();
  }
};
function pager(count) {
  const bar = el("div", null, "toolbar");
  if (offset)
    bar.append(
      button("Previous", () => {
        offset = Math.max(0, offset - 50);
        return refresh();
      }),
    );
  bar.append(el("span", "Page " + (offset / 50 + 1)));
  if (count === 50)
    bar.append(
      button("Next", () => {
        offset += 50;
        return refresh();
      }),
    );
  return bar;
}
async function refresh() {
  const seq = ++revision;
  notice();
  document.body.classList.toggle(
    "membership-plans",
    customer && section === "Membership",
  );
  $("#title").textContent = section;
  $("#eyebrow").textContent = customer
    ? "EXPENCIRCLE ACCOUNT"
    : "EXPENCIRCLE ADMIN";
  $("#description").textContent = customer
    ? ""
    : pageDescriptions[section] || "";
  for (const b of $("nav").querySelectorAll("[data-page]")) {
    b.classList.toggle("active", b.dataset.page === section);
    if (b.dataset.page === section) b.setAttribute("aria-current", "page");
    else b.removeAttribute("aria-current");
  }
  for (const card of content.querySelectorAll(".report-panel"))
    card.dispatchEvent(new Event("report-dispose"));
  content.replaceChildren(el("div", "Loading…", "loading-panel"));
  const out = el("div");
  try {
    await render(out);
    if (seq === revision) content.replaceChildren(out);
    else
      for (const card of out.querySelectorAll(".report-panel"))
        card.dispatchEvent(new Event("report-dispose"));
  } catch (e) {
    if (seq === revision) {
      content.replaceChildren(button("Try again", refresh));
      if (customer && section === "Membership" && /schema cache/i.test(e.message)) {
        notice("Membership is temporarily unavailable. You can keep using ExpenCircle and try again later.");
        return;
      }
      notice(e.message);
    }
  }
}
async function render(out) {
  const slice = "&limit=50&offset=" + offset;
  if (section === "Payment integration") {
    await renderPaymentIntegration(out);
    return;
  }
  if (["Overview", "Sales report", "Geography"].includes(section)) {
    await renderReport(out, section, {
      el,
      button,
      money,
      table,
      select,
      refresh,
      rpc,
      navigate,
    });
    return;
  }
  if (section === "Settings") {
    const access = await rpc("membership_access");
    out.append(
      el("h2", "Web membership rollout"),
      el(
        "p",
        access.enabled
          ? "Checkout and Plus limits are enabled."
          : "Checkout and Plus limits are paused.",
      ),
      button(access.enabled ? "Pause rollout" : "Enable rollout", async () => {
        if (
          confirm(
            "Change checkout availability and web Plus limits for all accounts?",
          )
        ) {
          await action("rollout", { enabled: !access.enabled });
          await refresh();
        }
      }),
    );
    return;
  }
  if (section === "Users") {
    const list = await rpc("console_users", {
      search_text: search,
      page_offset: offset,
    });
    const bar = el("form", null, "toolbar"),
      q = el("input");
    q.placeholder = "Find by email or user ID";
    q.value = search;
    bar.append(q, el("button", "Search"));
    bar.onsubmit = (e) => {
      e.preventDefault();
      search = q.value.trim();
      offset = 0;
      refresh();
    };
    out.append(
      bar,
      table(
        ["Email", "Access", "Joined (IST)", "", ""],
        list.map((u) => [
          u.email,
          u.plan,
          date(u.joined_at),
          button("Profile", () => profile(u)),
          button("Change access", () =>
            form(
              u.email,
              [
                ["plan", "Access", ["Plus", "Free"], u.plan],
                ["until", "Override expires", "datetime-local", future(30)],
                ["reason", "Reason", "textarea"],
              ],
              async (f) =>
                action("access", {
                  ...f,
                  until: new Date(f.until).toISOString(),
                  id: u.user_id,
                }),
              "Apply override",
            ),
          ),
        ]),
      ),
      pager(list.length),
    );
    return;
  }
  if (section === "Plans & pricing") {
    const [plans, access] = await Promise.all([
      rows("plus_prices", "&order=term"),
      rpc("membership_launch", { action: "status" }),
    ]);
    out.append(
      button(
        access.launchOffer
          ? "End yearly launch offer"
          : "Enable yearly launch offer",
        async () => {
          const activate = !access.launchOffer;
          if (
            !confirm(
              "Set the yearly price for new purchases to " +
                (activate ? "₹399" : "₹599") +
                "?",
            )
          )
            return;
          await rpc("membership_launch_offer", { activate });
          await refresh();
        },
      ),
    );
    const yearly = plans.find((plan) => plan.term === "yearly");
    const catalog = el("section", null, "admin-plan-grid");
    const free = el("article", null, "card");
    free.append(el("h2", "Free"), el("p", "₹0", "admin-plan-price"),
      el("p", "Expense tracking, budgets, split groups and bank SMS logging."),
      el("p", "1 GB of photo space per group · Up to 3 recurring reminders"));
    const personal = el("article", null, "card");
    personal.append(el("h2", "Personal"),
      el("p", "Monthly and yearly", "admin-plan-price"),
      el("p", "Calendar, custom date ranges and unlimited recurring reminders."),
      el("p", "2 GB per group · 5 complimentary boosts per paid account each year"));
    const family = el("article", null, "card admin-plan-family");
    family.append(el("h2", "Family"), el("p", "Yearly", "admin-plan-price"),
      el("p", "Each invited member receives Personal access, 2 GB per group and 5 annual boosts."),
      el("p", "Invite 1–4 extra members by email. Each person keeps their own ledger."));
    if (yearly) {
      const seats = el("select");
      seats.setAttribute("aria-label", "Extra Family members");
      for (let count = 1; count <= 4; count++) {
        const option = el("option", count + (count === 1 ? " extra member" : " extra members"));
        option.value = String(count);
        seats.append(option);
      }
      const total = el("p", null, "admin-plan-price");
      const updateTotal = () => {
        total.textContent = money(yearly.amount_paise + Number(seats.value) * 34900) + " / year total";
      };
      seats.onchange = updateTotal;
      updateTotal();
      family.append(el("p", money(yearly.amount_paise) + " base + ₹349 per extra member per year"), seats, total,
        el("p", "The base follows Personal yearly pricing. The extra-member rate is fixed at ₹349."));
    }
    catalog.append(free, personal, family);
    out.append(catalog);
    out.append(
      table(
        ["Personal billing period", "Price for new purchases", ""],
        plans.map((p) => [
          p.term,
          money(p.amount_paise),
          button("Edit price", () =>
            form(
              "Price for new purchases",
              [["amount", "Price in rupees", "number", p.amount_paise / 100]],
              (f) =>
                action("price", {
                  id: p.term,
                  paise: Math.round(f.amount * 100),
                }),
            ),
          ),
        ]),
      ),
    );
    return;
  }
  if (section === "Membership") {
    const [access, family, orders, location] = await Promise.all([
      rpc("membership_launch", { action: "start" }),
      rpc("membership_family"),
      rows("billing_orders", "&order=created_at.desc" + slice),
      locationPreference({ el, rpc, notice }),
    ]);
    const offers = await rows("plus_prices", "&order=term");
    renderMembership(
      out,
      { access, family, offers, orders },
      {
        el,
        button,
        table,
        date,
        navigate,
        openCheckout,
        checkPayment,
        verifySubscription,
        cancelSubscription,
        rpc,
        refresh,
      },
    );
    if (offset || orders.length === 50) out.append(pager(orders.length));
    if (location) out.append(location);
    return;
  }
  if (section === "Subscriptions") {
    const list = await rows(
      "billing_subscriptions",
      "&order=created_at.desc" + slice,
    );
    out.append(
      table(
        [
          "Plan",
          "Cycle rate",
          "Status",
          "Cycles",
          "Next charge / End (IST)",
          "Gateway",
          "",
          "",
        ],
        list.map((s) => [
          s.plan_kind === "family"
            ? "Family yearly (+" + s.seat_count + ")"
            : s.term === "yearly"
              ? "Personal yearly"
              : "Personal monthly",
          money(s.recurring_amount_paise) +
            (s.term === "yearly" ? "/yr" : "/mo"),
          s.cancel_at_period_end && s.status !== "cancelled"
            ? "Cancels at period end"
            : s.status,
          String(s.paid_cycles || 0),
          s.cancel_at_period_end
            ? date(s.current_period_end)
            : date(s.next_charge_at || s.current_period_end),
          s.provider,
          button("Check gateway", () => verifySubscription(s.id)),
          !s.cancel_at_period_end &&
          !["cancelled", "completed", "expired"].includes(s.status)
            ? button("Cancel auto-renew", () =>
                form(
                  "Cancel recurring subscription",
                  [["reason", "Reason", "textarea"]],
                  (f) => cancelSubscription(s.id, f.reason),
                  "Cancel subscription",
                ),
              )
            : "",
        ]),
      ),
      pager(list.length),
    );
    return;
  }
  if (section === "Payments") {
    const list = await rows("billing_orders", "&order=created_at.desc" + slice);
    out.append(
      table(
        [
          "Order",
          "Term",
          "Cycle",
          "Amount",
          "Status",
          "Paid through (IST)",
          "Gateway",
          "",
        ],
        list.map((o) => [
          o.id,
          o.plan_kind === "family"
            ? "Family yearly"
            : o.term === "yearly"
              ? "Personal yearly"
              : "Personal monthly",
          o.cycle_number ? "#" + o.cycle_number : "One-time",
          money(o.amount_paise),
          o.status,
          date(o.access_until),
          o.provider,
          o.status === "pending"
            ? button("Check payment", () => checkPayment(o.id))
            : button("Request refund", () =>
                form(
                  "Refund " + money(o.amount_paise),
                  [
                    [
                      "amount",
                      "Refund amount (₹)",
                      "number",
                      o.amount_paise / 100,
                    ],
                    ["reason", "Reason", "textarea"],
                  ],
                  (f) =>
                    billing("refund", {
                      order: o.id,
                      paise: Math.round(f.amount * 100),
                      reason: f.reason,
                    }),
                  "Submit refund",
                ),
              ),
        ]),
      ),
      pager(list.length),
    );
    return;
  }
  if (section === "Settlements") {
    const list = await rows(
      "billing_settlements",
      "&order=settled_on.desc" + slice,
    );
    out.append(
      button(
        "Record settlement",
        () =>
          form(
            "Record bank settlement",
            [
              ["id", "ExpenCircle paid order ID", "text"],
              ["reference", "Gateway settlement reference", "text"],
              ["fees", "Fees including fee tax (INR)", "number"],
              ["deposit", "Amount deposited for this order (INR)", "number"],
              [
                "date",
                "Bank settlement date",
                "date",
                new Date().toISOString().slice(0, 10),
              ],
            ],
            (f) =>
              action("settlement", {
                ...f,
                fees: Math.round(f.fees * 100),
                deposit: Math.round(f.deposit * 100),
              }),
          ),
        "primary",
      ),
      table(
        ["Bank date", "Reference", "Order", "Recorded fees", "Deposit"],
        list.map((x) => [
          x.settled_on,
          x.reference,
          x.order_id,
          money(x.fees_paise),
          money(x.deposit_paise),
        ]),
      ),
      pager(list.length),
    );
    return;
  }
  if (section === "Refunds") {
    const list = await rows(
      "billing_refunds",
      "&order=created_at.desc" + slice,
    );
    out.append(
      table(
        ["Order", "Amount", "Reason", "Status", "Requested (IST)", "", ""],
        list.map((r) => [
          r.order_id,
          money(r.amount_paise),
          r.reason,
          r.status,
          date(r.created_at),
          r.status === "pending"
            ? button("Check gateway", async () => {
                await billing("check_refund", {
                  order: r.order_id,
                  refund: r.id,
                });
                await refresh();
              })
            : "",
          r.status === "pending" && !r.gateway_id
            ? button("Retry submission", async () => {
                await billing("retry_refund", {
                  order: r.order_id,
                  refund: r.id,
                });
                await refresh();
              })
            : "",
        ]),
      ),
      pager(list.length),
    );
    return;
  }
  if (section === "Support") {
    if (customer)
      out.append(
        button(
          "Report an issue",
          () =>
            form(
              "Report an issue",
              [["description", "What happened?", "textarea"]],
              (f) => request("/rest/v1/support_tickets", f),
              "Send report",
            ),
          "primary",
        ),
      );
    const list = await rows(
      "support_tickets",
      "&order=created_at.desc" + slice,
    );
    out.append(
      table(
        ["Ticket", "User", "Issue", "Status", "Opened (IST)", ""],
        list.map((t) => [
          t.id,
          t.user_id,
          t.description,
          t.status,
          date(t.created_at),
          customer
            ? ""
            : button("Update", () =>
                form(
                  "Update support ticket",
                  [
                    [
                      "status",
                      "Status",
                      ["Open", "In progress", "Resolved"],
                      t.status,
                    ],
                  ],
                  (f) => action("ticket", { id: t.id, ...f }),
                ),
              ),
        ]),
      ),
      pager(list.length),
    );
    return;
  }
  if (section === "Messages") {
    out.append(
      button(
        "Compose message",
        () =>
          form(
            "Publish to the notification bell",
            [
              ["title", "Title", "text"],
              ["message", "Message", "textarea"],
              ["category", "Category", ["promo", "update", "tip"]],
              ["audience", "Audience", ["Everyone", "Free", "Plus"]],
              ["starts", "Publish at", "datetime-local", future(0)],
              ["expires", "Expires", "datetime-local", future(7)],
            ],
            async (f) => {
              const count = await rpc("console_audience_size", {
                segment: f.audience,
              });
              if (
                !confirm(
                  count +
                    " signed-in accounts match. Publish “" +
                    f.title +
                    "” to " +
                    f.audience +
                    "?",
                )
              )
                throw Error("Publication cancelled.");
              await action("publish", {
                ...f,
                starts: new Date(f.starts).toISOString(),
                expires: new Date(f.expires).toISOString(),
              });
            },
            "Review and publish",
          ),
        "primary",
      ),
    );
    const list = await rows(
      "app_notifications",
      "&order=created_at.desc" + slice,
    );
    out.append(
      table(
        ["Title", "Message", "Audience", "Starts (IST)", "Expires (IST)", ""],
        list.map((n) => [
          n.title,
          n.message,
          n.audience,
          date(n.starts_at),
          date(n.expires_at),
          n.is_active
            ? button("Withdraw", async () => {
                if (confirm("Withdraw this notification?")) {
                  await action("withdraw", { id: n.id });
                  await refresh();
                }
              })
            : "Withdrawn",
        ]),
      ),
      pager(list.length),
    );
    return;
  }
  const list = await rows("console_audit", "&order=id.desc" + slice);
  out.append(
    table(
      ["Time (IST)", "Action", "Target", "Details"],
      list.map((a) => [
        date(a.created_at),
        a.action,
        a.target,
        a.reason || JSON.stringify(a.details || {}),
      ]),
    ),
    pager(list.length),
  );
}
async function renderPaymentIntegration(out) {
  const gateways = await rpc("console_gateway_status");
  const intro = el("div", null, "card");
  intro.append(
    el("h2", "Checkout provider"),
    el(
      "p",
      "Save credentials for either provider, then select which one takes new payments.",
    ),
    el("small", "WEBHOOK URL"),
    el("p", supabaseUrl + "/functions/v1/console-payment-events", "mono"),
  );
  const setup = el("details");
  setup.append(el("summary", "Connect Cashfree & Razorpay webhooks"),
    el("p", "Gateways send payment, subscription charge, status change, and refund confirmations to the URL above, even when a customer closes checkout."),
    el("p", "Cashfree: open Payment Gateway → Developers → Webhooks AND Subscriptions → Webhooks. Add this endpoint URL and enable Payment/Refund events plus Subscription events (SUBSCRIPTION_PAYMENT_SUCCESS, SUBSCRIPTION_PAYMENT_FAILED, SUBSCRIPTION_PAYMENT_CANCELLED, SUBSCRIPTION_STATUS_CHANGED, SUBSCRIPTION_AUTH_STATUS)."),
    el("p", "Razorpay: enable subscription.authenticated, subscription.activated, subscription.charged, subscription.cancelled, subscription.halted, subscription.paused, and refund.processed using your saved webhook secret."),
    button("Copy webhook URL", async () => {
      await navigator.clipboard.writeText(supabaseUrl + "/functions/v1/console-payment-events");
      notice("Webhook URL copied.");
    }));
  intro.append(setup);
  out.append(intro);

  const cards = el("div", null, "grid");
  for (const [provider, name] of [
    ["cashfree", "Cashfree"],
    ["razorpay", "Razorpay"],
  ]) {
    const saved = gateways.find((gateway) => gateway.provider === provider);
    const card = el("div", null, "card");
    const label = saved?.active
      ? "Active for new payments"
      : saved
        ? "Credentials saved"
        : "Setup required";
    card.append(el("small", label), el("h2", name));
    if (saved)
      card.append(
        el(
          "p",
          (saved.mode === "live" ? "Live" : "Sandbox") +
            " · Updated " +
            date(saved.updated_at),
        ),
      );
    card.append(
      button(
        saved ? "Replace credentials" : "Add credentials",
        () => {
          const cashfree = provider === "cashfree";
          const fields = [
            [
              "mode",
              "Environment",
              ["sandbox", "live"],
              saved?.mode || "sandbox",
            ],
            ["keyId", cashfree ? "App ID" : "Key ID", "text"],
            ["secret", cashfree ? "Secret key" : "Key secret", "password"],
          ];
          if (!cashfree) fields.push(["webhook", "Webhook secret", "password"]);
          form(name + " credentials", fields, async (values) => {
            try {
              await rpc("console_save_gateway", {
                gateway_provider: provider,
                gateway_mode: values.mode,
                key_id: values.keyId,
                api_secret: values.secret,
                webhook_secret: values.webhook || null,
              });
            } catch (error) {
              const expected = [
                "Check the credentials and selected environment",
                "Use a separate Supabase project to change environments after creating orders",
                "Owner access required",
              ];
              throw Error(
                expected.includes(error.message)
                  ? error.message
                  : "Could not save gateway credentials. Verify the admin setup and try again.",
              );
            }
          });
        },
        saved ? "" : "primary",
      ),
    );
    if (saved && !saved.active) {
      card.append(
        button("Use for new payments", async () => {
          if (
            !confirm("Use " + name + " (" + saved.mode + ") for new payments?")
          )
            return;
          await rpc("console_activate_gateway", { gateway_provider: provider });
          await refresh();
        }),
      );
    }
    cards.append(card);
  }
  out.append(cards);
}

async function profile(u) {
  const dbFilter = "&user_id=eq." + encodeURIComponent(u.user_id);
  const [orders, subs, overrides, tickets] = await Promise.all([
    rows("billing_orders", dbFilter + "&order=created_at.desc&limit=25"),
    rows("billing_subscriptions", dbFilter + "&order=created_at.desc&limit=25"),
    rows("plan_overrides", dbFilter),
    rows("support_tickets", dbFilter + "&order=created_at.desc&limit=25"),
  ]);
  $("#title").textContent = u.email;
  const out = el("div");
  out.append(
    button("Back to users", refresh),
    el("p", u.user_id, "mono"),
    metric("Current access", u.plan),
  );
  if (overrides.length) {
    const o = overrides[0];
    out.append(
      el("p", "Override: " + o.plan + " through " + date(o.until_at)),
      button("Remove override", () =>
        form(
          "Restore purchased access",
          [["reason", "Reason", "textarea"]],
          (f) => action("restore", { id: u.user_id, ...f }),
        ),
      ),
    );
  }
  out.append(
    el("h2", "Subscriptions"),
    table(
      ["Plan", "Rate", "Status", "Cycles", "Next / End (IST)", "", ""],
      subs.map((s) => [
        s.plan_kind === "family"
          ? "Family yearly (+" + s.seat_count + ")"
          : s.term === "yearly"
            ? "Personal yearly"
            : "Personal monthly",
        money(s.recurring_amount_paise) +
          (s.term === "yearly" ? "/yr" : "/mo"),
        s.cancel_at_period_end && s.status !== "cancelled"
          ? "Cancels at period end"
          : s.status,
        String(s.paid_cycles || 0),
        date(
          s.cancel_at_period_end
            ? s.current_period_end
            : s.next_charge_at || s.current_period_end,
        ),
        button("Check", () => verifySubscription(s.id)),
        !s.cancel_at_period_end &&
        !["cancelled", "completed", "expired"].includes(s.status)
          ? button("Cancel", () =>
              form(
                "Cancel subscription",
                [["reason", "Reason", "textarea"]],
                (f) => cancelSubscription(s.id, f.reason),
                "Cancel auto-renew",
              ),
            )
          : "",
      ]),
    ),
    el("h2", "Recent payments"),
    table(
      ["Order", "Cycle", "Provider", "Amount", "Status", "Paid through"],
      orders.map((o) => [
        o.id,
        o.cycle_number ? "#" + o.cycle_number : "One-time",
        o.provider,
        money(o.amount_paise),
        o.status,
        date(o.access_until),
      ]),
    ),
    el("h2", "Support history"),
    table(
      ["Description", "Status", "Opened"],
      tickets.map((t) => [t.description, t.status, date(t.created_at)]),
    ),
  );
  content.replaceChildren(out);
}
async function sdk(src) {
  const script = el("script");
  await new Promise((resolve, reject) => {
    script.onload = resolve;
    script.onerror = () => reject(Error("Checkout could not load"));
    script.src = src;
    document.head.append(script);
  });
}
async function openCheckout(offer) {
  const options = await billing("checkout_options", {});
  const yearly = offer.term === "yearly";
  const isFamily = offer.kind === "family";
  const term = isFamily
    ? "Family yearly"
    : yearly
      ? "Personal yearly"
      : "Personal monthly";
  const recurringPaise = offer.recurring_paise ?? offer.amount_paise;
  const amount = money(offer.amount_paise);
  const recurringAmount = money(recurringPaise);
  const fields = options.requiresPhone
    ? [["phone", "10-digit mobile number", "tel"]]
    : [];
  for (let i = 0; i < (offer.seats || 0); i++)
    fields.push(["seat" + i, "Family member " + (i + 1) + " email", "email"]);
  form(
    term + " · " + amount,
    fields,
    (values) => {
      const invites = Array.from({ length: offer.seats || 0 }, (_, i) =>
        values["seat" + i].trim(),
      );
      return checkout(offer, options.provider, values.phone?.trim(), invites);
    },
    "Continue to mandate",
    false,
  );
  if (isFamily)
    $("#fields").prepend(
      el(
        "p",
        "After authorization, each invited person can accept from Membership using the email below.",
        "checkout-review",
      ),
    );
  const provider = options.provider === "cashfree" ? "Cashfree" : "Razorpay";
  $("#fields").prepend(
    el(
      "p",
      offer.amount_paise < recurringPaise
        ? amount +
            " today for your first month (10% off), then auto-renews monthly at " +
            recurringAmount +
            " through " +
            provider +
            ". Cancel anytime."
        : amount +
            " today, then auto-renews " +
            (yearly ? "yearly" : "monthly") +
            " at " +
            recurringAmount +
            " through " +
            provider +
            ". Cancel anytime.",
      "checkout-review",
    ),
  );
  if (options.mode === "sandbox")
    $("#fields").prepend(el("p", "Test checkout", "membership-availability"));
  const phoneInput = $("input[name='phone']");
  if (phoneInput) {
    phoneInput.autocomplete = "tel-national";
    phoneInput.inputMode = "numeric";
    phoneInput.pattern = "[0-9]{10}";
    phoneInput.maxLength = 10;
  }
}

async function checkPayment(orderId) {
  const result = await billing("verify", { order: orderId });
  await refresh();
  notice(
    result.status === "paid"
      ? customer
        ? "Payment confirmed. Your membership has been updated."
        : "Payment confirmed."
      : "Payment is awaiting confirmation. If you were charged, check its status in Payment history before trying again.",
  );
}

async function verifySubscription(subscriptionId) {
  const result = await billing("verify_subscription", {
    subscription: subscriptionId,
  });
  await refresh();
  notice(
    result.paidCycles > 0 || result.status === "active"
      ? customer
        ? "Subscription confirmed. Auto-renewal is active."
        : "Subscription synced (" + result.status + ")."
      : "Mandate authorization is awaiting confirmation. Check status shortly before trying again.",
  );
}

async function cancelSubscription(subscriptionId, reason) {
  await billing("cancel_subscription", {
    subscription: subscriptionId,
    ...(reason ? { reason } : {}),
  });
  await refresh();
  notice(
    customer
      ? "Auto-renewal cancelled. You keep access through the end of your paid period."
      : "Subscription cancelled.",
  );
}

async function checkout(offer, provider, phone, inviteEmails) {
  const returnUrl =
    location.origin +
    location.pathname +
    (customer && location.search.includes("view=membership")
      ? "?view=membership"
      : "");
  const c = await billing("checkout", {
    term: offer.term,
    phone,
    provider,
    expectedAmount: offer.amount_paise,
    expectedRecurring: offer.recurring_paise ?? offer.amount_paise,
    kind: offer.kind || "personal",
    useReward: offer.useReward === true,
    inviteEmails,
    returnUrl,
  });
  if (c.provider === "cashfree") {
    if (!window.Cashfree)
      await sdk("https://sdk.cashfree.com/js/v3/cashfree.js");
    dialog.close();
    await window
      .Cashfree({ mode: c.gatewayMode })
      .subscriptionsCheckout({
        subsSessionId: c.subsSessionId,
        redirectTarget: "_self",
      });
    await verifySubscription(c.id);
  } else {
    if (!window.Razorpay)
      await sdk("https://checkout.razorpay.com/v1/checkout.js");
    dialog.close();
    await new Promise((resolve) =>
      new window.Razorpay({
        key: c.key,
        subscription_id: c.subscriptionId,
        name: "ExpenCircle Plus",
        description:
          offer.kind === "family"
            ? "Family yearly subscription"
            : offer.term === "yearly"
              ? "Personal yearly subscription"
              : "Personal monthly subscription",
        handler: resolve,
        modal: { ondismiss: resolve },
      }).open(),
    );
    await verifySubscription(c.id);
  }
}
async function resetPassword(recoveryToken) {
  clearAdminSession();
  token = recoveryToken;
  try {
    await request("/auth/v1/user");
  } catch {
    token = "";
    await signin();
    notice("This reset link has expired. Request a new link and try again.");
    return;
  }

  $("#title").textContent = "Set a new password";
  form(
    "Set a new password",
    [
      ["password", "New password", "password"],
      ["confirm", "Confirm new password", "password"],
    ],
    async ({ password, confirm }) => {
      if (password !== confirm) throw Error("The passwords do not match.");
      await request("/auth/v1/user", { password }, "PUT");
      try {
        await request("/auth/v1/logout?scope=local", {});
      } catch {
        // Password update succeeded. Discard the recovery session locally.
      }
      dialog.close("password-updated");
    },
    "Update password",
    false,
  );
  dialog.addEventListener(
    "close",
    async () => {
      token = "";
      $("#title").textContent = "Sign in";
      await signin();
      if (dialog.returnValue === "password-updated")
        notice("Password updated. Sign in with your new password.");
    },
    { once: true },
  );
}

document.title = customer ? "ExpenCircle · Membership" : "ExpenCircle · Admin";
async function start() {
  const hash = new URLSearchParams(location.hash.slice(1));
  const query = new URLSearchParams(location.search);
  const returnedSub = customer ? query.get("sub") : null;
  if (returnedSub) {
    query.delete("sub");
    const cleanSearch = query.toString();
    history.replaceState(
      null,
      "",
      location.pathname +
        (cleanSearch ? "?" + cleanSearch : "") +
        location.hash,
    );
  }
  if (
    !customer &&
    (hash.get("type") === "recovery" || hash.has("error_code"))
  ) {
    history.replaceState(null, "", location.pathname + location.search);
    if (hash.get("type") === "recovery" && hash.get("access_token")) {
      await resetPassword(hash.get("access_token"));
      return;
    }
    notice("This reset link is invalid or expired. Request a new link.");
  }
  if (customer) {
    const storageKey =
      "sb-" + new URL(supabaseUrl).hostname.split(".")[0] + "-auth-token";
    try {
      const saved = JSON.parse(localStorage.getItem(storageKey) || "null");
      if (saved?.access_token && saved.expires_at > Date.now() / 1000 + 60) {
        token = saved.access_token;
        user = await request("/auth/v1/user");
        await enter();
        if (returnedSub) await verifySubscription(returnedSub);
        return;
      }
    } catch {
      token = "";
    }
  } else if (await restoreAdminSession()) {
    return;
  }
  await signin();
}
start();
