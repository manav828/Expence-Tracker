import { renderReport, locationPreference } from "./reports.js";
import { renderMembership } from "./membership.js";
import { renderPaymentIntegration } from "./payment_integration.js";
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
  userPlanFilter = "All plans",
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
    error.code = result?.error_code ?? result?.code;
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
    const val = typeof x === "object" && x !== null ? x.value : x;
    const label = typeof x === "object" && x !== null ? x.label : x;
    const o = el("option", label);
    o.value = val;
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
  for (const [key, name, type, val, options] of fields) {
    const l = el("label", name);
    let i;
    if (Array.isArray(type)) {
      const firstVal = typeof type[0] === "object" && type[0] !== null ? type[0].value : type[0];
      i = select(type, val ?? firstVal, () => {});
    } else {
      i = el(type === "textarea" ? "textarea" : "input");
      if (type !== "textarea") i.type = type;
      if (type === "password") i.autocomplete = "new-password";
      i.value = val ?? "";
      if (type === "number") {
        i.min = options?.min != null ? String(options.min) : ["fees", "deposit"].includes(key) ? "0" : "0.01";
        i.step = options?.step != null ? String(options.step) : "0.01";
      }
    }
    i.name = key;
    i.required = !options?.optional;
    l.append(i);
    if (options?.helper) l.append(el("small", options.helper, "field-help"));
    $("#fields").append(l);
  }
  const plan = $("#fields [name=plan]");
  const seatLimit = $("#fields [name=extra_member_limit]");
  if (plan && seatLimit) {
    const update = () => {
      const family = plan.value === "Family";
      seatLimit.disabled = !family;
      seatLimit.closest("label").hidden = !family;
    };
    plan.addEventListener("change", update);
    update();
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
    link.href = "/login";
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

      await enter();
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
      ["Management", ["Users", "Plans & pricing", "App updates", "Messages", "Support"]],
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
  "Plans & pricing": "Manage Personal and Family prices for new purchases.",
  Subscriptions:
    "Track active auto-renewing plans and recurring billing mandates.",
  Payments: "Review checkout and renewal cycle orders.",
  Refunds: "Follow customer refunds from request to completion.",
  Settlements:
    "Record deposits and gateway fees from your settlement statements.",
  "Payment integration":
    "Manage gateway credentials and the provider for new payments.",
  Messages: "Schedule and manage in-app announcements.",
  "App updates": "Manage Android update prompts by Google Play version code.",
  Support: "Track issues reported by customers.",
  Activity: "Review changes made by workspace administrators.",
  Settings: "Manage checkout availability and Plus access rules.",
};
const adminSlug = (page) => page.toLowerCase().replace(/ & /g, "-").replace(/ /g, "-");
const adminPages = new Map(navigation.flatMap(([, pages]) => pages.map(page => [adminSlug(page), page])));
function adminSection() {
  const slug = location.pathname.split("/").filter(Boolean)[1];
  return adminPages.get(slug ?? new URLSearchParams(location.search).get("section")) ?? "Overview";
}
async function navigate(page, historyMode = "push") {
  if (!customer && historyMode !== "none") {
    const url = "/admin/" + adminSlug(page);
    if (url !== location.pathname + location.search) {
      if (historyMode === "replace") history.replaceState(null, "", url + location.search);
      else history.pushState(null, "", url);
    }
  }
  section = page;
  offset = 0;
  await refresh();
}
window.addEventListener("popstate", () => {
  if (!customer && adminVerified) void navigate(adminSection(), "none");
});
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
      const group = el(customer ? "div" : "details", null, "nav-group");
      group.append(
        el(customer ? "span" : "summary", title, "nav-caption"),
        ...pages.map((page) => {
          const link = customer ? button(page, () => navigate(page), "nav-link") : el("a", page, "nav-link");
          if (!customer) {
            link.href = "/admin/" + adminSlug(page);
            link.onclick = (event) => {
              if (event.ctrlKey || event.metaKey || event.shiftKey || event.altKey || event.button !== 0) return;
              event.preventDefault();
              void navigate(page);
            };
          }
          link.dataset.page = page;
          return link;
        }),
      );
      return group;
    }),
  );
  await navigate(customer ? navigation[0][1][0] : adminSection(), "replace");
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
    if (b.dataset.page === section) {
      b.setAttribute("aria-current", "page");
      const group = b.closest("details");
      if (group) group.open = true;
    }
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
const familySeatOptions = [
  { value: "0", label: "0 additional members (owner only)" },
  { value: "1", label: "1 additional member (2 people total)" },
  { value: "2", label: "2 additional members (3 people total)" },
  { value: "3", label: "3 additional members (4 people total)" },
  { value: "4", label: "4 additional members (5 people total)" },
];
async function openAccessForm(u, onDone) {
  let capacity = 4;
  if (u.plan === "Family") {
    capacity = await rpc("console_family_grant_limit", { head: u.user_id }).catch((error) => {
      if (error.code === "PGRST202") return 4;
      throw error;
    });
  }
  return form(
    u.email,
    [
      ["plan", "Access", ["Plus", "Free", "Family"], u.plan],
      [
        "extra_member_limit",
        "Additional Family members allowed",
        familySeatOptions,
        String(capacity),
        { helper: "Applies when Family access is selected (0 to 4 extra seats)." },
      ],
      ["until", "Override expires", "datetime-local", future(30)],
      ["reason", "Reason", "textarea"],
    ],
    async (f) => {
      if (f.plan === "Family") {
        await rpc("console_grant_family", {
          head: u.user_id,
          until_at: new Date(f.until).toISOString(),
          reason: f.reason,
          extra_member_limit: Number(f.extra_member_limit),
        });
      } else {
        await action("access", {
          ...f,
          until: new Date(f.until).toISOString(),
          id: u.user_id,
        });
      }
      if (onDone) await onDone();
    },
    "Apply override",
    !onDone,
  );
}
async function render(out) {
  const slice = "&limit=50&offset=" + offset;
  if (section === "Payment integration") {
    await renderPaymentIntegration(out, { el, button, rpc, notice, refresh, date, supabaseUrl });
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
    const list = await rpc("console_users_filtered", {
      search_text: search,
      page_offset: offset,
      plan_filter: userPlanFilter,
    });
    const bar = el("form", null, "toolbar"),
      q = el("input");
    q.placeholder = "Find by email or user ID";
    q.value = search;
    const planFilter = select(["All plans", "Free", "Plus", "Family"], userPlanFilter, (value) => {
      userPlanFilter = value;
      offset = 0;
      refresh();
    });
    planFilter.setAttribute("aria-label", "Filter users by plan");
    bar.append(q, planFilter, el("button", "Search"));
    bar.onsubmit = (e) => {
      e.preventDefault();
      search = q.value.trim();
      offset = 0;
      refresh();
    };
    out.append(
      bar,
      table(
        ["Email", "Access", "Joined (IST)", "", "", ""],
        list.map((u) => [
          u.email,
          u.plan,
          date(u.joined_at),
          button("Profile", () => profile(u)),
          u.plan === "Family" ? button("Add Family member", () =>
            form("Add a member to " + u.email + "’s Family", [
              ["email", "Member email", "email"],
              ["reason", "Reason", "textarea"],
            ], (f) => rpc("console_family_add_member", {
              head: u.user_id, member_email: f.email, reason: f.reason,
            }), "Add member"),
          ) : el("span", "—"),
          button("Change access", () => openAccessForm(u)),
        ]),
      ),
      pager(list.length),
    );
    return;
  }
  if (section === "Plans & pricing") {
    let dynamicReady = true;
    const plans = await rpc("membership_pricing").catch((error) => {
      if (error.code !== "PGRST202") throw error;
      dynamicReady = false;
      return rows("plus_prices", "&order=term");
    });
    const labels = {
      monthly: "Personal monthly",
      yearly: "Personal yearly",
      family_base: "Family yearly base",
      family_member: "Additional Family member per year",
    };
    const compareNode = (originalPaise, currentPaise) => {
      if (originalPaise > currentPaise) {
        const box = el("span", null, "price-compare");
        const off = Math.round(((originalPaise - currentPaise) / originalPaise) * 100);
        box.append(
          el("del", money(originalPaise), "price-strike"),
          el("strong", money(currentPaise)),
        );
        if (off > 0) box.append(el("span", off + "% off", "promo-badge"));
        return box;
      }
      return el("strong", money(currentPaise));
    };
    if (!dynamicReady) {
      out.append(
        el(
          "p",
          "Run migration 20261211000400_admin_pricing_and_family_limits.sql in Supabase to enable promotional prices and Family pricing controls.",
          "card",
        ),
      );
    }
    const planRows = Object.entries(labels)
      .map(([term, label]) => {
        const plan = plans.find((entry) => entry.term === term);
        if (!plan) return null;
        const original = Math.max(plan.original_paise ?? 0, plan.amount_paise);
        const promoted = original > plan.amount_paise;
        return [
          label,
          promoted ? el("del", money(original), "price-strike") : money(original),
          promoted
            ? (() => {
                const cell = el("span", money(plan.amount_paise));
                const off = Math.round(((original - plan.amount_paise) / original) * 100);
                if (off > 0) cell.append(el("span", off + "% off", "promo-badge"));
                return cell;
              })()
            : "—",
          compareNode(original, plan.amount_paise),
          dynamicReady
            ? button("Edit price", () =>
                form(
                  label,
                  [
                    [
                      "original",
                      "Original price (₹)",
                      "number",
                      original / 100,
                      { min: 1, helper: "Shown crossed out when a promotional price is set." },
                    ],
                    [
                      "promotion",
                      "Promotional / discounted price (₹)",
                      "number",
                      promoted ? plan.amount_paise / 100 : "",
                      {
                        optional: true,
                        min: 1,
                        helper: "Optional. Must be lower than the original price. Leave blank to remove any promotion.",
                      },
                    ],
                  ],
                  (f) => {
                    const origPaise = Math.round(Number(f.original) * 100);
                    const hasPromo = String(f.promotion ?? "").trim() !== "";
                    const promoPaise = hasPromo ? Math.round(Number(f.promotion) * 100) : null;
                    if (!Number.isFinite(origPaise) || origPaise < 100) {
                      throw Error("Enter an original price of at least ₹1.");
                    }
                    if (promoPaise !== null && (!Number.isFinite(promoPaise) || promoPaise < 100 || promoPaise >= origPaise)) {
                      throw Error("Promotional price must be at least ₹1 and lower than the original price.");
                    }
                    return rpc("console_set_membership_price", {
                      price_key: term,
                      original_price: origPaise,
                      promotion_price: promoPaise,
                    });
                  },
                ),
              )
            : button("Edit price", () =>
                form(
                  "Price for new purchases",
                  [["amount", "Price in rupees", "number", plan.amount_paise / 100, { min: 1 }]],
                  (f) => action("price", { id: term, paise: Math.round(Number(f.amount) * 100) }),
                ),
              ),
        ];
      })
      .filter(Boolean);
    out.append(
      el("p", "Manage original and promotional pricing for Personal and Family plans. New checkouts and pricing pages reflect these rates immediately."),
      table(
        ["Plan / Rate", "Original price", "Promotional price", "Customer display & checkout", ""],
        planRows,
      ),
    );
    const basePlan = plans.find((p) => p.term === "family_base") ?? plans.find((p) => p.term === "yearly");
    const memberPlan = plans.find((p) => p.term === "family_member");
    if (basePlan && memberPlan) {
      const baseOrig = Math.max(basePlan.original_paise ?? 0, basePlan.amount_paise);
      const memberOrig = Math.max(memberPlan.original_paise ?? 0, memberPlan.amount_paise);
      out.append(
        el("h2", "Family yearly totals"),
        table(
          ["Household size", "Additional members", "Yearly price", "Breakdown"],
          [1, 2, 3, 4].map((extra) => {
            const origTotal = baseOrig + extra * memberOrig;
            const curTotal = basePlan.amount_paise + extra * memberPlan.amount_paise;
            return [
              extra + 1 + " people",
              extra + (extra === 1 ? " extra member" : " extra members"),
              compareNode(origTotal, curTotal),
              money(basePlan.amount_paise) + " base + " + extra + " × " + money(memberPlan.amount_paise),
            ];
          }),
        ),
      );
    }
    return;
  }
  if (section === "Membership") {
    const [membership, family, orders, location] = await Promise.all([
      rpc("membership_launch", { action: "start" }).then(async (access) => {
        try {
          return { access, periods: await rpc("membership_access_period") };
        } catch (error) {
          if (error.code !== "PGRST202") throw error;
          return { access, periods: null };
        }
      }),
      rpc("membership_family"),
      rows("billing_orders", "&order=created_at.desc" + slice),
      locationPreference({ el, rpc, notice }),
    ]);
    const offers = await rpc("membership_pricing").catch((error) => {
      if (error.code !== "PGRST202") throw error;
      return rows("plus_prices", "&order=term");
    });
    renderMembership(
      out,
      { ...membership, family, offers, orders },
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
          "Send feedback",
          () =>
            form(
              "Send feedback",
              [["category", "Type", ["Issue", "Suggestion"]], ["description", "Describe your issue or idea", "textarea"]],
              (f) => request("/rest/v1/support_tickets", f),
              "Send feedback",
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
        ["Ticket", "User", "Type", "Feedback", "Status", "Opened (IST)", ""],
        list.map((t) => [
          t.id,
          t.user_id,
          t.category || "Issue",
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
  if (section === "App updates") {
    const rows = await rpc("console_play_updates");
    function edit(row = {}) {
      form("Android update message", [
        ["code", "Play version code", "number", row.version_code, { min: 1, step: 1 }],
        ["version", "Version name", "text", row.version_name],
        ["title", "Title (60 characters)", "text", row.title ?? "Update available"],
        ["message", "Message (240 characters)", "textarea", row.message],
        ["mode", "Google Play update flow", ["flexible", "immediate"], row.mode,
          { helper: "Flexible downloads in the background. Immediate opens Play’s full-screen flow if supported. Reserve it for critical fixes." }],
        ["illustration", "Illustration", ["rocket", "none"], row.illustration],
        ["status", "Status", ["Inactive", "Active"], row.active ? "Active" : "Inactive"],
      ], async (f) => {
        const code = Number(f.code);
        if (!row.version_code && rows.some(r => r.version_code === code))
          throw new Error("This version code already exists. Edit its message instead.");
        await rpc("console_save_play_update", {
          p_code: code, p_version: f.version, p_title: f.title, p_message: f.message,
          p_mode: f.mode, p_illustration: f.illustration, p_active: f.status === "Active",
        });
      });
      $("#fields [name=code]").readOnly = !!row.version_code;
      for (const [key, size] of [["version", 30], ["title", 60], ["message", 240]])
        $("#fields [name=" + key + "]").maxLength = size;
    }
    out.append(
      button("Add update", () => edit(), "primary"),
      el("p", "Use the target release code. Only users offered that update by Google Play can see the prompt. Inactive hides it. Missing entries use default text."),
      table(["Version", "Code", "Title", "Message", "Flow", "Status", ""],
        rows.map(r => [r.version_name, String(r.version_code), r.title, r.message,
          r.mode, r.active ? "Active" : "Inactive", button("Edit", () => edit(r))])),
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
async function profile(u) {
  const dbFilter = "&user_id=eq." + encodeURIComponent(u.user_id);
  const [orders, subs, overrides, tickets, familyGrant] = await Promise.all([
    rows("billing_orders", dbFilter + "&order=created_at.desc&limit=25"),
    rows("billing_subscriptions", dbFilter + "&order=created_at.desc&limit=25"),
    rows("plan_overrides", dbFilter),
    rows("support_tickets", dbFilter + "&order=created_at.desc&limit=25"),
    rpc("console_user_family", { head: u.user_id }).catch((error) => {
      if (error.code === "PGRST202") return null;
      throw error;
    }),
  ]);
  $("#title").textContent = u.email;
  const out = el("div");
  const bar = el("div", null, "toolbar");
  bar.append(
    button("Back to users", refresh),
    button("Change access", async () => {
      await openAccessForm(u, async () => {
        const latest = await rpc("console_users_filtered", {
          search_text: u.user_id,
          page_offset: 0,
          plan_filter: "All plans",
        }).catch(() => []);
        await profile(latest[0] ?? u);
      });
    }),
  );
  out.append(
    bar,
    el("p", u.user_id, "mono"),
    metric("Current access", u.plan),
  );
  if (familyGrant) {
    const seats = Array.isArray(familyGrant.seats) ? familyGrant.seats : [];
    out.append(
      el(
        "p",
        "Family grant through " +
          date(familyGrant.endsAt) +
          " · Additional members allowed: " +
          familyGrant.seatLimit +
          " (" +
          seats.length +
          " used)",
      ),
    );
    if (seats.length) {
      out.append(
        table(
          ["Member email", "Status"],
          seats.map((seat) => [seat.email, seat.accepted ? "Accepted" : "Invited"]),
        ),
      );
    }
  }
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
  if (!options.requiresPhone) return checkout(offer, options.provider);

  const existing = $(".membership-billing-phone");
  const phoneValue = existing?.querySelector("input").value || "";
  existing?.remove();
  if (/^\d{10}$/.test(phoneValue)) return checkout(offer, options.provider, phoneValue);

  const form = el("form", null, "card membership-billing-phone");
  const label = el("label", "Billing mobile number");
  const phone = el("input");
  phone.type = "tel";
  phone.autocomplete = "tel-national";
  phone.inputMode = "numeric";
  phone.pattern = "[0-9]{10}";
  phone.maxLength = 10;
  phone.required = true;
  phone.value = phoneValue;
  label.append(phone);
  const submit = el("button", "Continue to payment", "primary");
  form.append(label, submit);
  form.onsubmit = async (event) => {
    event.preventDefault();
    submit.disabled = true;
    try {
      await checkout(offer, options.provider, phone.value);
    } catch (error) {
      notice(error.message);
    } finally {
      submit.disabled = false;
    }
  };
  $(".membership-pricing").prepend(form);
  phone.focus();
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

async function openRazorpay(session) {
  if (!window.expenCircleMembershipCheckout) {
    await sdk("/app/membership_checkout.js");
  }
  return window.expenCircleMembershipCheckout(session);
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

async function checkout(offer, provider, phone) {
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
    ...(offer.kind === "family" ? { extraSeats: offer.seats } : {}),
    returnUrl,
  });
  if (c.provider === "cashfree") {
    if (!window.Cashfree)
      await sdk("https://sdk.cashfree.com/js/v3/cashfree.js");
    await window
      .Cashfree({ mode: c.gatewayMode })
      .subscriptionsCheckout({
        subsSessionId: c.subsSessionId,
        redirectTarget: "_self",
      });
    await verifySubscription(c.id);
  } else {
    const outcome = await openRazorpay(c);
    if (outcome.status !== "submitted") {
      await refresh();
      notice(outcome.status === "failed" ? "Payment failed. You can try again." : "Checkout closed.");
      return;
    }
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
