const formatPrice = new Intl.NumberFormat("en-IN", {
  style: "currency",
  currency: "INR",
  minimumFractionDigits: 0,
  maximumFractionDigits: 2,
});
const price = (paise) => {
  const formatted = formatPrice.format(paise / 100);
  return paise % 10 === 0 && paise % 100 !== 0 ? formatted + "0" : formatted;
};
const dateOnly = new Intl.DateTimeFormat("en-IN", {
  day: "numeric",
  month: "short",
  year: "numeric",
  timeZone: "Asia/Kolkata",
});
const membershipDate = (value) => value ? dateOnly.format(new Date(value)) : null;

function membershipTitle(period) {
  if (period.source === "trial") return "Personal · Free month";
  const plan = period.kind === "family" ? "Family" : "Personal";
  return period.term ? plan + " " + period.term : plan;
}

function renderCurrentPlan(access, periods, el) {
  const card = el("section", null, "membership-current");
  const trialActive = !periods && access.plan === "Plus" &&
    access.trialEnds && new Date(access.trialEnds) > new Date();
  const current = periods?.current ||
    (trialActive ? { source: "trial", endsAt: access.trialEnds } : null);
  const upcoming = periods?.upcoming;
  card.append(
    el("p", "Current plan", "membership-current-label"),
    el("h2", current ? membershipTitle(current) : access.plan === "Plus" ? "Personal" : "Free"),
  );
  const dates = el("dl", null, "membership-period-dates");
  function addDate(label, value) {
    if (!value) return;
    const row = el("div");
    row.append(el("dt", label), el("dd", membershipDate(value)));
    dates.append(row);
  }
  addDate("Started", current?.startsAt);
  addDate(current?.source === "trial" ? "Trial ends"
    : current?.source === "subscription" ? "Current period ends"
      : "Access ends", current?.endsAt);
  if (dates.childElementCount) card.append(dates);
  if (upcoming?.startsAt) {
    const next = el("div", null, "membership-upcoming");
    next.append(
      el("h3", "Upcoming · " + membershipTitle(upcoming)),
      el("p", "Starts " + membershipDate(upcoming.startsAt) +
        (upcoming.endsAt ? " · Ends " + membershipDate(upcoming.endsAt) : "")),
    );
    card.append(next);
  }
  return card;
}

const benefits = [
  [
    "Unlimited recurring reminders",
    "Keep recurring bills together without the three-reminder limit.",
  ],
  ["Spending calendar", "See your income and expenses laid out by day."],
  ["Custom date ranges", "Review spending for the dates you choose."],
  [
    "Group photo boosts",
    "Get five complimentary 5 GB, 48-hour boosts per account each year while paid access is active.",
  ],
];

export const smsBenefit = "Auto-log expenses from bank SMS (Android)";

const comparisons = [
  ["Income, expenses, multi-entry and split groups", "Included", "Included"],
  ["Budgets, one-time reminders and data export", "Included", "Included"],
  [smsBenefit, "Included", "Included"],
  ["Active recurring bill reminders", "Up to 3", "Unlimited"],
  ["Spending calendar", "—", "Included"],
  ["Custom date ranges", "Included", "Included"],
  ["Photo space per Split group you create", "1 GB", "2 GB"],
  ["Included group boosts per account", "—", "5 per year"],
];

function subscriptionTitle(sub) {
  if (sub.planKind === "family") {
    return (
      "Family yearly · +" +
      sub.seatCount +
      (sub.seatCount === 1 ? " member" : " members")
    );
  }
  return sub.term === "yearly" ? "Personal yearly" : "Personal monthly";
}

function subscriptionBadge(sub) {
  if (sub.cancelAtPeriodEnd && sub.status !== "cancelled") {
    return "Cancels at period end";
  }
  switch (sub.status) {
    case "active":
      return "Auto-renewing";
    case "authenticated":
      return "Mandate active";
    case "past_due":
      return "Payment issue";
    case "paused":
      return "Paused";
    case "cancelled":
      return "Cancelled";
    case "completed":
      return "Completed";
    default:
      return sub.status || "Pending";
  }
}

export function renderMembership(out, { access, periods, family, offers, orders }, ui) {
  const {
    el,
    button,
    table,
    date,
    openCheckout,
    navigate,
    rpc,
    refresh,
    verifySubscription,
    cancelSubscription,
  } = ui;
  const active = access.plan === "Plus";
  const sub = access.activeSubscription;
  const hasLiveAutoRenew = Boolean(
    sub &&
      !sub.cancelAtPeriodEnd &&
      ["authenticated", "active", "past_due", "paused"].includes(sub.status),
  );
  const monthly = offers.find((p) => p.term === "monthly");
  const yearly = offers.find((p) => p.term === "yearly");
  const familyBase = offers.find((p) => p.term === "family_base") ?? yearly;
  const familyMember = offers.find((p) => p.term === "family_member") ?? {amount_paise: 34900};
  const originalPrice = (offer) => Math.max(offer.original_paise ?? 0, offer.amount_paise);
  const launch = Boolean(access.launchOffer && yearly?.amount_paise === 39900);
  const familyTotal = (seats) => familyBase.amount_paise + seats * familyMember.amount_paise;
  const regularFamilyTotal = (seats) => originalPrice(familyBase) + seats * originalPrice(familyMember);
  const rewardActive =
    !access.rewardUsed && new Date(access.rewardUntil).getTime() > Date.now();

  const dashboard = el("div", null, "membership-overview");
  const hero = el("section", null, "membership-hero");
  const copy = el("div", null, "membership-hero-copy");
  copy.append(
    el("span", "ExpenCircle Plus", "membership-kicker"),
    el("h1", "See what’s due. Know what you spent."),
    el(
      "p",
      "Set every recurring reminder you need, see spending by day and review any date range on web.",
    ),
  );
  const art = el("div", null, "membership-hero-art");
  art.setAttribute("aria-hidden", "true");
  const logo = el("img");
  logo.src = "/assets/screen/logos/logo.png";
  logo.alt = "";
  art.append(logo);
  hero.append(copy, art);
  dashboard.append(renderCurrentPlan(access, periods, el), hero);
  out.append(dashboard);

  if (sub) {
    const subCard = el("section", null, "membership-detail membership-sub-card");
    const heading = el("div", null, "membership-sub-heading");
    heading.append(
      el("h2", subscriptionTitle(sub)),
      el("span", subscriptionBadge(sub), "membership-saving"),
    );
    const meta = el("div", null, "membership-sub-meta");
    const cycleSuffix = sub.term === "yearly" ? " / year" : " / month";
    meta.append(
      el(
        "p",
        price(sub.recurringAmountPaise) +
          cycleSuffix +
          " via " +
          (sub.provider === "cashfree" ? "Cashfree" : "Razorpay") +
          " · " +
          (sub.paidCycles || 0) +
          (sub.paidCycles === 1 ? " cycle paid" : " cycles paid"),
      ),
    );
    if (sub.cancelAtPeriodEnd) {
      meta.append(
        el(
          "p",
          sub.currentPeriodEnd
            ? "Auto-renewal is off. Access stays active through " +
                date(sub.currentPeriodEnd) +
                "."
            : "Auto-renewal has been cancelled.",
        ),
      );
    } else if (sub.nextChargeAt || sub.currentPeriodEnd) {
      meta.append(
        el(
          "p",
          "Next automatic charge: " +
            date(sub.nextChargeAt || sub.currentPeriodEnd),
        ),
      );
    }

    const actions = el("div", null, "membership-sub-actions");
    actions.append(
      button("Check status", () => verifySubscription(sub.id)),
    );
    if (
      !sub.cancelAtPeriodEnd &&
      !["cancelled", "completed", "expired"].includes(sub.status)
    ) {
      actions.append(
        button("Cancel auto-renew", async () => {
          const untilText = sub.currentPeriodEnd
            ? " Your Plus access stays active through " +
              date(sub.currentPeriodEnd) +
              "."
            : "";
          if (
            !confirm(
              "Cancel automatic renewal for " +
                subscriptionTitle(sub) +
                "?" +
                untilText +
                " You will not be billed again.",
            )
          ) {
            return;
          }
          await cancelSubscription(sub.id);
        }),
      );
    }
    subCard.append(heading, meta, actions);
    out.append(subCard);
  }

  if (family.incoming.length || family.owned.length) {
    const invites = el("section", null, "membership-detail family-invites");
    invites.append(el("h2", "Family invitations"));
    for (const invite of family.incoming) {
      invites.append(
        el(
          "p",
          "You have a Family seat available through " +
            date(invite.through) +
            ".",
        ),
        button(
          "Accept Family invitation",
          async () => {
            await rpc("membership_family", { accept_order: invite.order });
            await refresh();
          },
          "primary",
        ),
      );
    }
    for (const invite of family.owned) {
      const row = el("div", null, "family-invite-row");
      row.append(
        el("span", invite.email),
        el("span", invite.accepted ? "Accepted" : "Pending"),
      );
      if (!invite.accepted) {
        const share = el("a", "Share by email");
        const query = new URLSearchParams({
          subject: "Your ExpenCircle Family invitation",
          body:
            "I added you to ExpenCircle Family. Sign in with this email at " +
            new URL("/membership", location.origin).href +
            " and accept your seat under Family invitations.",
        });
        share.href =
          "mailto:" +
          encodeURIComponent(invite.email) +
          "?" +
          query.toString().replaceAll("+", "%20");
        row.append(share);
      }
      invites.append(row);
    }
    out.append(invites);
  }

  if (
    access.enabled &&
    !hasLiveAutoRenew &&
    monthly &&
    (access.rewardAvailable || rewardActive)
  ) {
    const card = el(
      "section",
      null,
      "membership-reward" + (rewardActive ? " reward-revealed" : ""),
    );
    card.append(
      el(
        "h2",
        rewardActive ? "You unlocked 10% off" : "Reveal your thank-you reward",
      ),
      el(
        "p",
        rewardActive
          ? "Get your first month for " +
              price(Math.round(monthly.amount_paise * 0.9)) +
              ", then renew automatically at " +
              price(monthly.amount_paise) +
              "/month. Offer valid by " +
              date(access.rewardUntil) +
              "."
          : "Your free month is complete. Reveal a 10% offer on your first month of Personal.",
      ),
    );
    if (rewardActive) {
      const discounted = Math.round(monthly.amount_paise * 0.9);
      card.append(
        button(
          "Start first month for " + price(discounted),
          () =>
            openCheckout({
              ...monthly,
              amount_paise: discounted,
              recurring_paise: monthly.amount_paise,
              useReward: true,
            }),
          "primary",
        ),
      );
    } else
      card.append(
        button(
          "Scratch to reveal",
          async () => {
            await rpc("membership_launch", { action: "reveal" });
            await refresh();
          },
          "membership-scratch",
        ),
      );
    out.append(card);
  }

  function planAction(label, action, cls) {
    const text = !access.enabled
      ? "Checkout paused"
      : hasLiveAutoRenew
        ? "Manage subscription above"
        : label;
    const control = button(text, action, cls);
    control.disabled = !access.enabled || hasLiveAutoRenew;
    return control;
  }
  function highlights(items) {
    const list = el("ul", null, "membership-highlights");
    for (const item of items) list.append(el("li", item));
    return list;
  }

  const pricing = el("section", null, "membership-pricing");
  pricing.append(
    el(
      "h2",
      hasLiveAutoRenew ? "Compare subscription plans" : "Explore plans",
    ),
  );
  if (!access.enabled || offers.length === 0) {
    pricing.append(
      el(
        "p",
        "You can compare the plans below. Checkout is temporarily paused.",
        "membership-availability",
      ),
    );
  }
  if (offers.length) {
    const cards = el("div", null, "membership-cards");
    for (const offer of [monthly, yearly].filter(Boolean)) {
      const annual = offer.term === "yearly";
      const discounted =
        !annual &&
        !hasLiveAutoRenew &&
        (access.firstMonthOffer || access.rewardAvailable || rewardActive);
      const payable = discounted
        ? Math.round(offer.amount_paise * 0.9)
        : offer.amount_paise;
      const featured = annual;
      const card = el(
        "article",
        null,
        "membership-option" + (featured ? " membership-option-featured" : ""),
      );
      const name = el("div", null, "membership-option-heading");
      name.append(el("h3", annual ? "Personal yearly" : "Personal monthly"));
      if (originalPrice(offer) > offer.amount_paise || (annual && launch))
        name.append(el("span", "Promotion", "membership-saving"));
      if (discounted)
        name.append(el("span", "First month · 10% off", "membership-saving"));
      const amount = el("p", null, "membership-price");
      if (discounted)
        amount.append(
          el("del", price(offer.amount_paise), "membership-reference"),
        );
      if (!discounted && (originalPrice(offer) > offer.amount_paise || (annual && launch))) {
        const regularPrice = originalPrice(offer) > offer.amount_paise ? originalPrice(offer) : 59900;
        const reference = el("del", price(regularPrice), "membership-reference");
        const regular = el("span", "Regular ", "membership-reference-label");
        regular.append(reference);
        amount.append(regular);
      }
      amount.append(
        el("strong", price(payable)),
        el("span", annual ? " / year" : " / month"),
      );
      card.append(
        name,
        amount,
        el(
          "p",
          annual
            ? price(Math.round(offer.amount_paise / 12)) +
                "/month equivalent. Auto-renews at " +
                price(offer.amount_paise) +
                "/year. Cancel anytime."
            : discounted
              ? "First month costs " +
                price(payable) +
                ", then auto-renews at " +
                price(offer.amount_paise) +
                "/month. Cancel anytime."
              : "Auto-renews at " +
                price(offer.amount_paise) +
                "/month. Cancel anytime.",
          "membership-price-note",
        ),
        highlights([
          smsBenefit,
          "Spending calendar",
          "Unlimited recurring bill reminders",
          "2 GB per Split group you create",
          "5 group photo boosts per account each year with paid access",
        ]),
        planAction(
          annual ? "Subscribe yearly" : "Subscribe monthly",
          async () => {
            if (discounted && access.rewardAvailable) {
              await rpc("membership_launch", { action: "reveal" });
            }
            await openCheckout(
              discounted
                ? {
                    ...offer,
                    amount_paise: payable,
                    recurring_paise: offer.amount_paise,
                    useReward: true,
                  }
                : { ...offer, recurring_paise: offer.amount_paise },
            );
          },
          featured ? "primary membership-cta" : "membership-cta",
        ),
      );
      cards.append(card);
    }
    if (yearly) {
      const familyCard = el("article", null, "membership-option family-offer");
      const seatControl = el("select");
      seatControl.setAttribute("aria-label", "Extra Family members");
      for (let i = 1; i <= 4; i++) {
        const option = el(
          "option",
          i + (i === 1 ? " extra member" : " extra members"),
        );
        option.value = String(i);
        seatControl.append(option);
      }
      const heading = el("div", null, "membership-option-heading");
      heading.append(el("h3", "Family yearly"));
      const promoBadge = el("span", "Promotion", "membership-saving");
      heading.append(promoBadge);
      const initialFamilyTotal = familyTotal(1);
      const total = el("strong", price(initialFamilyTotal));
      const totalLine = el("p", null, "membership-price");
      const regular = el("del", "", "membership-reference");
      totalLine.append(regular, total, el("span", " / year subscription"));
      seatControl.onchange = () => {
        const seats = Number(seatControl.value);
        const current = familyTotal(seats);
        const original = regularFamilyTotal(seats);
        const hasPromo = original > current;
        promoBadge.hidden = !hasPromo;
        total.textContent = price(current);
        regular.hidden = !hasPromo;
        regular.textContent = price(original);
      };
      seatControl.onchange();
      familyCard.append(
        heading,
        el(
          "p",
          "Personal access for each person, with separate private ledgers. Auto-renews yearly.",
        ),
        el(
          "p",
          price(familyBase.amount_paise) + " for you + " + price(familyMember.amount_paise) + " per extra member per year",
        ),
        seatControl,
        totalLine,
        highlights([
          smsBenefit,
          "Personal access for each member",
          "2 GB per Split group each member creates",
          "5 group photo boosts per member each year with paid access",
        ]),
        planAction(
          "Subscribe Family",
          () => {
            const totalPaise =
              familyTotal(Number(seatControl.value));
            return openCheckout({
              term: "yearly",
              kind: "family",
              seats: Number(seatControl.value),
              amount_paise: totalPaise,
              recurring_paise: totalPaise,
            });
          },
          "primary membership-cta",
        ),
      );
      cards.append(familyCard);
    }
    const free = el("section", null, "membership-detail membership-free");
    free.append(
      el("h3", active ? "ExpenCircle Free" : "You can keep using Free"),
      el(
        "p",
        "Log expenses, set budgets, split bills, and share photos with 1 GB per group you create.",
      ),
      highlights([smsBenefit]),
    );
    pricing.append(
      cards,
      free,
      el(
        "p",
        "Recurring plans renew on the billing schedule shown at checkout. You can cancel auto-renewal anytime.",
        "membership-billing-note",
      ),
    );
  }
  out.append(pricing);

  const features = el("section", null, "membership-features");
  features.append(el("h2", "Included with both Plus plans"));
  const featureGrid = el("div", null, "membership-benefit-grid");
  for (const [title, description] of benefits) {
    const benefit = el("div", null, "membership-benefit");
    const tick = el("span", "✓", "membership-tick");
    tick.setAttribute("aria-hidden", "true");
    benefit.append(tick, el("h3", title), el("p", description));
    featureGrid.append(benefit);
  }
  const sms = el("section", null, "membership-detail sms-preview");
  sms.append(
    el("span", "Included in every plan · Android", "membership-kicker"),
    el("h2", "Auto-log expenses from bank SMS"),
    el(
      "p",
      "Enable SMS detection on Android to turn supported bank alerts into entries you can review or edit.",
    ),
    el("p", "Sample debit  ·  ₹320 spent via UPI", "sms-example"),
  );
  const comparison = el("details", null, "membership-detail");
  comparison.append(
    el("summary", "Compare Free and Plus"),
    table(["Features", "Free", "Plus"], comparisons),
  );
  features.append(featureGrid, sms, comparison);
  out.append(features);

  const history = el("details", null, "membership-detail");
  history.append(
    el(
      "summary",
      "Payment history" + (orders.length ? " (" + orders.length + ")" : ""),
    ),
  );
  if (orders.length) {
    history.append(
      table(
        [
          "Payment date (IST)",
          "Plan",
          "Cycle",
          "Amount",
          "Status",
          "Access starts (IST)",
          "Access ends (IST)",
          "",
        ],
        orders.map((order) => [
          date(order.paid_at || order.created_at),
          order.plan_kind === "family"
            ? "Family yearly"
            : order.term === "yearly"
              ? "Personal yearly"
              : "Personal monthly",
          order.cycle_number ? "#" + order.cycle_number : "One-time",
          price(order.amount_paise),
          order.status === "paid" ? "Paid" : "Awaiting confirmation",
          membershipDate(order.access_from),
          membershipDate(order.access_until),
          order.status === "pending"
            ? button("Check payment", () => ui.checkPayment(order.id))
            : "",
        ]),
      ),
    );
  } else history.append(el("p", "You have no payments yet."));
  out.append(history);

  const help = el("div", null, "membership-help");
  help.append(
    el("span", "Questions about a subscription?"),
    button("Get billing help", () => navigate("Support")),
  );
  out.append(help);
}
