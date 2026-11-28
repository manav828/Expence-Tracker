const dayMs = 86400000;
const iso = (timestamp) => new Date(timestamp).toISOString().slice(0, 10);
const dateParts = new Intl.DateTimeFormat("en-CA", {
  timeZone: "Asia/Kolkata",
  year: "numeric",
  month: "2-digit",
  day: "2-digit",
});
function indiaToday() {
  const parts = Object.fromEntries(
    dateParts.formatToParts(new Date()).map((p) => [p.type, p.value]),
  );
  return parts.year + "-" + parts.month + "-" + parts.day;
}
const dayLabel = new Intl.DateTimeFormat("en-IN", {
  day: "numeric",
  month: "short",
  timeZone: "UTC",
});
const fmtDay = (day) => dayLabel.format(new Date(day));
const count = new Intl.NumberFormat("en-IN");
const countryNames = new Intl.DisplayNames(["en-IN"], { type: "region" });
const countryLabel = (code) =>
  code ? countryNames.of(code) : "Unknown location";
const compact = new Intl.NumberFormat("en-IN", {
  style: "currency",
  currency: "INR",
  notation: "compact",
  compactDisplay: "short",
  maximumFractionDigits: 1,
});

let period = "30",
  range,
  geoSort = "gross";

function rangeFor(option) {
  const to = indiaToday();
  const from =
    option === "month"
      ? to.slice(0, 7) + "-01"
      : iso(Date.parse(to) - (Number(option) - 1) * dayMs);
  return { from, to };
}

function downloadCsv(name, headers, rows) {
  const cell = (value) => {
    const raw = String(value ?? "");
    const safe =
      typeof value === "string" && /^\s*[=+@-]/.test(raw) ? "'" + raw : raw;
    return '"' + safe.replaceAll('"', '""') + '"';
  };
  const csv = [headers, ...rows]
    .map((row) => row.map(cell).join(","))
    .join("\r\n");
  const url = URL.createObjectURL(
    new Blob(["\ufeff", csv], { type: "text/csv;charset=utf-8;" }),
  );
  const link = document.createElement("a");
  link.href = url;
  link.download = name;
  link.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}

function controls(view, { el, button, refresh }, exportRows) {
  const bar = el("div", null, "report-toolbar");
  const dates = el("div", null, "date-control");
  dates.append(el("span", "Date range · IST", "field-caption"));
  for (const [value, label] of [
    ["7", "Last 7 days"],
    ["30", "Last 30 days"],
    ["90", "Last 90 days"],
    ["month", "This month"],
  ]) {
    const control = button(
      label,
      () => {
        period = value;
        range = rangeFor(value);
        return refresh();
      },
      "date-preset",
    );
    control.setAttribute("aria-pressed", String(period === value));
    dates.append(control);
  }
  const picker = el("details", null, "custom-dates");
  picker.append(el("summary", "Custom range"));
  const form = el("form", null, "date-popover");
  for (const [key, title] of [
    ["from", "From"],
    ["to", "To"],
  ]) {
    const input = el("input");
    input.type = "date";
    input.name = key;
    input.value = range[key];
    input.required = true;
    input.max = indiaToday();
    const label = el("label", title);
    label.append(input);
    form.append(label);
  }
  const error = el("p", null, "field-error");
  error.setAttribute("role", "alert");
  const submit = el("button", "Apply dates", "primary");
  form.append(error, submit);
  form.onsubmit = (event) => {
    event.preventDefault();
    const next = Object.fromEntries(new FormData(form));
    if (
      next.from > next.to ||
      Date.parse(next.to) - Date.parse(next.from) > 365 * dayMs
    ) {
      error.textContent = "Choose a date range of up to 366 days.";
      return;
    }
    range = next;
    period = "custom";
    refresh();
  };
  picker.append(form);
  dates.append(picker);
  const tools = el("div", null, "report-actions");
  tools.append(
    el(
      "span",
      fmtDay(range.from) +
        " – " +
        fmtDay(range.to) +
        " " +
        range.to.slice(0, 4),
    ),
    button("Export CSV", () => exportRows(view), "export-button"),
  );
  bar.append(dates, tools);
  return bar;
}

function panel(el, title, caption, cls = "") {
  const node = el("section", null, "card report-panel " + cls);
  node.append(el("h2", title));
  if (caption) node.append(el("p", caption, "muted"));
  return node;
}

function change(current, before) {
  if (!before) return current ? "New in this period" : "No change";
  const delta = ((current - before) / Math.abs(before)) * 100;
  return (delta > 0 ? "+" : "") + delta.toFixed(1) + "% vs previous period";
}

function stat(el, title, value, caption, highlight = false) {
  const node = el("div", null, "stat" + (highlight ? " stat-featured" : ""));
  node.append(
    el("span", title, "stat-label"),
    el("strong", value),
    el("span", caption, "stat-caption"),
  );
  return node;
}

function collectionsChart(daily, { el, money, table }) {
  const card = panel(
    el,
    "Collections over time",
    "Successful charges and completed refunds by day",
  );
  const legend = el("div", null, "chart-legend");
  legend.append(
    el("span", "Gross collected", "legend-gross"),
    el("span", "Refunds", "legend-refunds"),
  );
  card.append(legend);
  if (!daily.some((d) => d.gross || d.refunded)) {
    card.append(
      el(
        "div",
        "No sales or completed refunds in this date range.",
        "report-empty",
      ),
    );
    return card;
  }
  const wrap = el("div", null, "plot");
  const canvas = el("canvas");
  canvas.setAttribute(
    "aria-label",
    "Daily collections and refunds chart. Exact values are in the daily breakdown.",
  );
  canvas.setAttribute("role", "img");
  const detail = el("div", null, "chart-tooltip");
  detail.hidden = true;
  wrap.append(canvas, detail);
  card.append(wrap);
  const details = el("details", null, "daily-details");
  details.append(
    el("summary", "View daily breakdown"),
    table(
      [
        "Date (IST)",
        "Paid orders",
        "Gross collected",
        "Refunds",
        "After refunds",
      ],
      daily.map((d) => [
        d.day,
        count.format(d.sales),
        money(d.gross),
        money(d.refunded),
        money(d.gross - d.refunded),
      ]),
    ),
  );
  card.append(details);
  let bounds,
    selected = -1;
  const max = Math.max(
    100,
    ...daily.flatMap((d) => [Number(d.gross), Number(d.refunded)]),
  );
  const unit = 10 ** Math.floor(Math.log10(max));
  const ceiling = Math.ceil(max / unit) * unit;
  function draw() {
    if (!wrap.isConnected || !wrap.clientWidth) return;
    const width = wrap.clientWidth,
      height = wrap.clientHeight,
      dpr = window.devicePixelRatio || 1;
    canvas.width = width * dpr;
    canvas.height = height * dpr;
    const ctx = canvas.getContext("2d");
    ctx.scale(dpr, dpr);
    const left = 56,
      right = width - 14,
      top = 12,
      bottom = height - 30;
    bounds = { left, right };
    const x = (i) =>
      daily.length === 1
        ? (left + right) / 2
        : left + ((right - left) * i) / (daily.length - 1);
    const y = (value) => bottom - ((bottom - top) * value) / ceiling;
    ctx.font = "11px system-ui";
    ctx.textBaseline = "middle";
    for (let i = 0; i <= 4; i++) {
      const value = (ceiling * i) / 4,
        line = y(value);
      ctx.beginPath();
      ctx.moveTo(left, line);
      ctx.lineTo(right, line);
      ctx.strokeStyle = "#e4eae6";
      ctx.lineWidth = 1;
      ctx.stroke();
      ctx.fillStyle = "#587068";
      ctx.textAlign = "right";
      ctx.fillText(compact.format(value / 100), left - 8, line);
    }
    const ticks = Math.min(width > 675 ? 7 : 4, daily.length);
    for (let i = 0; i < ticks; i++) {
      const index =
        ticks === 1 ? 0 : Math.round((i * (daily.length - 1)) / (ticks - 1));
      ctx.textAlign = i === 0 ? "left" : i === ticks - 1 ? "right" : "center";
      ctx.fillText(fmtDay(daily[index].day), x(index), bottom + 17);
    }
    for (const [key, color] of [
      ["gross", "#078469"],
      ["refunded", "#bf795a"],
    ]) {
      const points = daily.map((d, i) => [x(i), y(d[key])]);
      ctx.beginPath();
      points.forEach(([px, py], i) =>
        i ? ctx.lineTo(px, py) : ctx.moveTo(px, py),
      );
      ctx.strokeStyle = color;
      ctx.lineWidth = 2;
      ctx.lineJoin = "round";
      ctx.stroke();
      if (key === "gross" && points.length > 1) {
        ctx.lineTo(x(points.length - 1), bottom);
        ctx.lineTo(x(0), bottom);
        ctx.closePath();
        const gradient = ctx.createLinearGradient(0, top, 0, bottom);
        gradient.addColorStop(0, "#25ad8a45");
        gradient.addColorStop(1, "#25ad8a02");
        ctx.fillStyle = gradient;
        ctx.fill();
      }
      if (points.length === 1 || selected >= 0) {
        const [px, py] = points[Math.max(selected, 0)];
        ctx.beginPath();
        ctx.arc(px, py, 3, 0, 2 * Math.PI);
        ctx.fillStyle = color;
        ctx.fill();
      }
    }
  }
  const observer = new ResizeObserver(draw);
  observer.observe(wrap);
  card.addEventListener("report-dispose", () => observer.disconnect(), {
    once: true,
  });
  canvas.onpointermove = (event) => {
    if (!bounds) return;
    const { left, right } = bounds,
      local = event.clientX - canvas.getBoundingClientRect().left;
    const i = Math.round(
      Math.max(0, Math.min(1, (local - left) / (right - left))) *
        (daily.length - 1),
    );
    const row = daily[i];
    selected = i;
    draw();
    detail.textContent =
      fmtDay(row.day) +
      " · Sales " +
      money(row.gross) +
      " · Refunds " +
      money(row.refunded);
    detail.style.left =
      Math.max(8, Math.min(local, wrap.clientWidth - 245)) + "px";
    detail.hidden = false;
  };
  canvas.onpointerleave = () => {
    selected = -1;
    detail.hidden = true;
    draw();
  };
  return card;
}

function geography(report, ui) {
  const { el, money, table, select, refresh } = ui;
  const rows = report.geography.map((g) => ({
    ...g,
    countryName: countryLabel(g.country),
  }));
  const signupTotal = rows.reduce((n, r) => n + Number(r.accounts), 0);
  const saleTotal = rows.reduce((n, r) => n + Number(r.sales), 0);
  const knownAccounts = rows.reduce(
    (n, r) => n + (r.country ? Number(r.accounts) : 0),
    0,
  );
  const knownSales = rows.reduce(
    (n, r) => n + (r.country ? Number(r.sales) : 0),
    0,
  );
  const cards = el("div", null, "stat-grid");
  cards.append(
    stat(
      el,
      "Signups with location",
      count.format(knownAccounts) + " / " + count.format(signupTotal),
      "Current account preference",
      true,
    ),
    stat(
      el,
      "Orders with location",
      count.format(knownSales) + " / " + count.format(saleTotal),
      "Location recorded at checkout",
    ),
    stat(
      el,
      "Markets with activity",
      count.format(
        new Set(rows.filter((r) => r.country).map((r) => r.country)).size,
      ),
      "Countries represented in this period",
    ),
  );
  const card = panel(
    el,
    "Country and region",
    "Optional, self-reported locations. Orders without a recorded location appear as Unknown.",
  );
  const sort = select(["gross", "accounts", "sales"], geoSort, (key) => {
    geoSort = key;
    refresh();
  });
  ["Sort by sales value", "Sort by signups", "Sort by order count"].forEach(
    (label, i) => (sort.options[i].textContent = label),
  );
  sort.setAttribute("aria-label", "Sort geographic report");
  card.append(sort);
  rows.sort(
    (a, b) =>
      Number(b[geoSort]) - Number(a[geoSort]) ||
      a.countryName.localeCompare(b.countryName),
  );
  if (rows.length) {
    const mx = Math.max(1, ...rows.map((r) => Number(r[geoSort])));
    card.append(
      table(
        [
          "Country",
          "State or region",
          "Signups",
          "Paid orders",
          "Buyers",
          "Gross collected",
        ],
        rows.map((r) => {
          const label = el("div", r.countryName, "geo-name");
          const meter = el("span", null, "geo-meter");
          meter.style.width = (100 * r[geoSort]) / mx + "%";
          label.append(meter);
          return [
            label,
            r.region || "—",
            count.format(r.accounts),
            count.format(r.sales),
            count.format(r.buyers),
            money(r.gross),
          ];
        }),
      ),
    );
  } else
    card.append(
      el("div", "No signups or sales in this date range.", "report-empty"),
    );
  return [cards, card];
}

export async function renderReport(out, view, ui) {
  const { el, button, money, table, rpc, navigate } = ui;
  range ??= rangeFor(period);
  const selected = { ...range };
  let report;
  try {
    report = await rpc("console_report", {
      from_date: selected.from,
      to_date: selected.to,
    });
  } catch (error) {
    if (!/console_report|PGRST202/i.test(error.message)) throw error;
    out.append(
      panel(
        el,
        "Reports are awaiting setup",
        "Apply the admin reports migration in Supabase to load sales and geographic data.",
      ),
    );
    return;
  }
  const daily = report.daily;
  const totals = Object.fromEntries(
    ["gross", "refunded", "sales", "accounts"].map((k) => [
      k,
      daily.reduce((n, d) => n + Number(d[k]), 0),
    ]),
  );
  const isGeo = view === "Geography";
  out.append(
    controls(view, ui, () => {
      const suffix = selected.from + "_" + selected.to + ".csv";
      if (isGeo)
        downloadCsv(
          "expencircle-geography-" + suffix,
          [
            "Country",
            "State or region",
            "Signups",
            "Paid orders",
            "Buyers",
            "Gross INR",
          ],
          report.geography.map((g) => [
            countryLabel(g.country),
            g.region,
            g.accounts,
            g.sales,
            g.buyers,
            g.gross / 100,
          ]),
        );
      else
        downloadCsv(
          "expencircle-sales-" + suffix,
          [
            "Date (IST)",
            "Paid orders",
            "Gross INR",
            "Refunded INR",
            "After refunds INR",
            "New accounts",
          ],
          daily.map((d) => [
            d.day,
            d.sales,
            d.gross / 100,
            d.refunded / 100,
            (d.gross - d.refunded) / 100,
            d.accounts,
          ]),
        );
    }),
  );
  if (isGeo) {
    out.append(...geography(report, ui));
    return;
  }
  const stats = el("div", null, "stat-grid");
  stats.append(
    stat(
      el,
      "Gross collected",
      money(totals.gross),
      change(totals.gross, report.previous.gross),
      true,
    ),
    stat(
      el,
      "After refunds",
      money(totals.gross - totals.refunded),
      money(totals.refunded) + " refunded",
    ),
    stat(
      el,
      "Paid orders",
      count.format(totals.sales),
      change(totals.sales, report.previous.sales),
    ),
    stat(
      el,
      view === "Overview" ? "New accounts" : "Average order",
      view === "Overview"
        ? count.format(totals.accounts)
        : totals.sales
          ? money(totals.gross / totals.sales)
          : "—",
      view === "Overview"
        ? change(totals.accounts, report.previous.accounts)
        : "Gross collected per paid order",
    ),
  );
  out.append(stats);
  const layout = el("div", null, "report-split");
  layout.append(collectionsChart(daily, ui));
  const side = panel(
    el,
    view === "Overview" ? "Needs attention" : "Payment health",
    view === "Overview"
      ? "Open items across your workspace"
      : "Checkout and renewal performance",
  );
  if (view === "Overview") {
    for (const [label, value, target] of [
      ["Pending refunds", report.pending_refunds, "Refunds"],
      ["Open support tickets", report.open_tickets, "Support"],
    ]) {
      const line = button(label, () => navigate(target), "attention-row");
      line.append(el("strong", count.format(value)));
      side.append(line);
    }
    side.append(
      stat(
        el,
        "Active paying users",
        count.format(report.paid_users),
        "Currently covered by a paid term",
      ),
      button("Open sales report", () => navigate("Sales report"), "primary"),
    );
  } else {
    const started = Number(report.checkout.started),
      due = Number(report.due);
    for (const [title, value, description] of [
      [
        "Checkout conversion",
        started
          ? ((100 * report.checkout.converted) / started).toFixed(1) + "%"
          : "—",
        report.checkout.converted +
          " of " +
          started +
          " checkout orders paid by period end",
      ],
      [
        "On-time renewal",
        due ? ((100 * report.renewed) / due).toFixed(1) + "%" : "—",
        report.renewed + " of " + due + " prepaid terms renewed before expiry",
      ],
      [
        "Recorded bank deposits",
        money(report.deposited),
        money(report.fees) + " in recorded gateway fees",
      ],
    ])
      side.append(stat(el, title, value, description));
  }
  layout.append(side);
  out.append(layout);
  const breakdown = panel(
    el,
    "Sales by plan and gateway",
    "Captured orders. Bank deposits are recorded separately.",
  );
  if (report.breakdown.length)
    breakdown.append(
      table(
        ["Plan", "Gateway", "Paid orders", "Gross collected"],
        report.breakdown.map((r) => [
          r.term === "yearly" ? "Plus yearly" : "Plus monthly",
          r.provider === "cashfree" ? "Cashfree" : "Razorpay",
          count.format(r.sales),
          money(r.gross),
        ]),
      ),
    );
  else
    breakdown.append(
      el("div", "No paid orders to break down in this period.", "report-empty"),
    );
  out.append(breakdown);
}

const indiaRegions = [
  "Andaman and Nicobar Islands",
  "Andhra Pradesh",
  "Arunachal Pradesh",
  "Assam",
  "Bihar",
  "Chandigarh",
  "Chhattisgarh",
  "Dadra and Nagar Haveli and Daman and Diu",
  "Delhi",
  "Goa",
  "Gujarat",
  "Haryana",
  "Himachal Pradesh",
  "Jammu and Kashmir",
  "Jharkhand",
  "Karnataka",
  "Kerala",
  "Ladakh",
  "Lakshadweep",
  "Madhya Pradesh",
  "Maharashtra",
  "Manipur",
  "Meghalaya",
  "Mizoram",
  "Nagaland",
  "Odisha",
  "Puducherry",
  "Punjab",
  "Rajasthan",
  "Sikkim",
  "Tamil Nadu",
  "Telangana",
  "Tripura",
  "Uttar Pradesh",
  "Uttarakhand",
  "West Bengal",
];
// Browser-supported ISO region labels. Omit unnamed and macroregion codes.
const countryCodes = Array.from({ length: 26 * 26 }, (_, i) =>
  String.fromCharCode(65 + Math.floor(i / 26), 65 + (i % 26)),
)
  .filter((code) => code !== "ZZ" && countryLabel(code) !== code)
  .sort((a, b) => countryLabel(a).localeCompare(countryLabel(b)));

export async function locationPreference({ el, rpc, notice }) {
  let saved;
  try {
    saved = await rpc("reporting_location");
  } catch {
    return null;
  }
  const card = el("details", null, "card location-preference");
  card.append(
    el("summary", "Location for reports · optional"),
    el(
      "p",
      "Share a country or region for aggregate reporting. Your selection is recorded on future orders.",
      "muted",
    ),
  );
  const form = el("form");
  const country = el("select"),
    region = el("select");
  const countryField = el("label", "Country"),
    regionField = el("label", "State or union territory");
  function option(value, label) {
    const o = el("option", label);
    o.value = value;
    return o;
  }
  country.append(
    option("", "Prefer not to say"),
    ...countryCodes.map((code) => option(code, countryLabel(code))),
  );
  region.append(
    option("", "Prefer not to say"),
    ...indiaRegions.map((name) => option(name, name)),
  );
  country.value = saved?.country || "";
  region.value = saved?.region || "";
  countryField.append(country);
  regionField.append(region);
  function sync() {
    regionField.hidden = country.value !== "IN";
    if (regionField.hidden) region.value = "";
  }
  country.onchange = sync;
  sync();
  const save = el("button", "Save location", "primary");
  form.append(countryField, regionField, save);
  card.append(form);
  form.onsubmit = async (event) => {
    event.preventDefault();
    save.disabled = true;
    try {
      await rpc("reporting_location", {
        country_code: country.value || null,
        region_name: region.value || null,
        save: true,
      });
      card.open = false;
      notice("Location preference saved.");
    } catch (e) {
      notice(e.message);
    } finally {
      save.disabled = false;
    }
  };
  return card;
}
