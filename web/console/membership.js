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

const comparisons = [
  ["Income, expenses, multi-entry and split groups", "Included", "Included"],
  ["Budgets, one-time reminders and data export", "Included", "Included"],
  ["Bank SMS logging on Android", "Included", "Included"],
  ["Active recurring bill reminders", "Up to 3", "Unlimited"],
  ["Spending calendar and custom date ranges", "—", "Included"],
  ["Photo space per Split group you create", "1 GB", "2 GB"],
  ["Included group boosts per account", "—", "5 per year"],
];

export function renderMembership(out, { access, family, offers, orders }, ui) {
  const { el, button, table, date, openCheckout, navigate, rpc, refresh } = ui;
  const active = access.plan === "Plus";
  const monthly = offers.find((p) => p.term === "monthly");
  const yearly = offers.find((p) => p.term === "yearly");
  const launch = Boolean(access.launchOffer && yearly?.amount_paise === 39900);
  const rewardActive =
    !access.rewardUsed && new Date(access.rewardUntil).getTime() > Date.now();

  const hero = el("section", null, "membership-hero");
  const copy = el("div", null, "membership-hero-copy");
  copy.append(
    el("span", "ExpenCircle Plus", "membership-kicker"),
    el("h1", "See what’s due. Know what you spent."),
    el(
      "p",
      "Set every recurring reminder you need, see spending by day and review any date range on web.",
    ),
    el(
      "span",
      active
        ? access.trialEnds && new Date(access.trialEnds) > new Date()
          ? "Free month through " + date(access.trialEnds)
          : "Current plan · Plus"
        : "Current plan · Free",
      "current-membership",
    ),
  );
  const art = el("div", null, "membership-hero-art");
  art.setAttribute("aria-hidden", "true");
  const logo = el("img");
  logo.src = "/assets/screen/logos/logo.png";
  logo.alt = "";
  art.append(logo);
  hero.append(copy, art);
  out.append(hero);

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
  if (access.enabled && monthly && (access.rewardAvailable || rewardActive)) {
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
          ? "Use it for one Personal month by " + date(access.rewardUntil) + "."
          : "Your free month is complete. Reveal your offer for your next Personal month.",
      ),
    );
    if (rewardActive) {
      const discounted = Math.round(monthly.amount_paise * 0.9);
      card.append(
        button(
          "Get one month for " + price(discounted),
          () =>
            openCheckout({
              ...monthly,
              amount_paise: discounted,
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
    const control = button(access.enabled ? label : "Checkout paused", action, cls);
    control.disabled = !access.enabled;
    return control;
  }
  function highlights(items) {
    const list = el("ul", null, "membership-highlights");
    for (const item of items) list.append(el("li", item));
    return list;
  }
  const pricing = el("section", null, "membership-pricing");
  pricing.append(
    el("h2", active ? "Extend your membership" : "Find your plan"),
  );
  if (!access.enabled || offers.length === 0) {
    pricing.append(
      el("p", "You can compare the plans below. Checkout is temporarily paused.", "membership-availability"),
    );
  }
  if (offers.length) {
    const cards = el("div", null, "membership-cards");
    for (const offer of [monthly, yearly].filter(Boolean)) {
      const annual = offer.term === "yearly";
      const discounted = !annual && (access.firstMonthOffer || access.rewardAvailable || rewardActive);
      const payable = discounted ? Math.round(offer.amount_paise * 0.9) : offer.amount_paise;
      const featured = annual;
      const card = el(
        "article",
        null,
        "membership-option" + (featured ? " membership-option-featured" : ""),
      );
      const name = el("div", null, "membership-option-heading");
      name.append(el("h3", annual ? "Personal yearly" : "Personal monthly"));
      if (annual && launch)
        name.append(el("span", "Launch offer", "membership-saving"));
      if (discounted) name.append(el("span", "First month · 10% off", "membership-saving"));
      const amount = el("p", null, "membership-price");
      if (discounted) amount.append(el("del", price(offer.amount_paise), "membership-reference"));
      if (annual && launch) {
        const reference = el("del", "₹599", "membership-reference");
        reference.setAttribute("aria-label", "Regular yearly price ₹599");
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
                "/month equivalent. Pay " +
                price(offer.amount_paise) +
                " per year."
            : discounted
              ? "Your first month costs " + price(payable) + ". Renew manually for " + price(offer.amount_paise) + "."
              : price(offer.amount_paise) + " for one month.",
          "membership-price-note",
        ),
        highlights(["Spending calendar and custom date ranges", "Unlimited recurring bill reminders", "2 GB per Split group you create", "5 group photo boosts per account each year with paid access"]),
        planAction(
          (active ? "Extend with " : "Choose ") +
            (annual ? "yearly" : "monthly"),
          async () => {
            if (discounted && access.rewardAvailable) {
              await rpc("membership_launch", { action: "reveal" });
            }
            await openCheckout(discounted ? { ...offer, amount_paise: payable, useReward: true } : offer);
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
      const total = el("strong", price(yearly.amount_paise + 34900));
      const totalLine = el("p", null, "membership-price");
      totalLine.append(total, el("span", " / year total"));
      seatControl.onchange = () => {
        total.textContent = price(
          yearly.amount_paise + Number(seatControl.value) * 34900,
        );
      };
      familyCard.append(
        el("h3", "Family yearly"),
        el(
          "p",
          "Personal access for each person, with separate private ledgers.",
        ),
        el(
          "p",
          price(yearly.amount_paise) + " for you + ₹349 per extra member",
        ),
        seatControl,
        totalLine,
        highlights(["Personal access for each member", "2 GB per Split group each member creates", "5 group photo boosts per member each year with paid access"]),
        planAction(
          "Choose Family",
          () =>
            openCheckout({
              term: "yearly",
              kind: "family",
              seats: Number(seatControl.value),
              amount_paise:
                yearly.amount_paise + Number(seatControl.value) * 34900,
            }),
          "primary membership-cta",
        ),
      );
      cards.append(familyCard);
    }
    const free = el("section", null, "membership-detail membership-free");
    free.append(
      el("h3", active ? "ExpenCircle Free" : "You can keep using Free"),
      el("p", "Log expenses, set budgets, split bills, and share photos with 1 GB per group you create."),
    );
    pricing.append(
      cards,
      free,
      el(
        "p",
        "One payment upfront. Renew manually whenever you want.",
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
  sms.append(el("span", "Included on Free · Android", "membership-kicker"),
    el("h2", "Turn a bank text into an entry"),
    el("p", "Enable bank SMS detection on Android for supported debit and credit messages. Try a sample in Profile & Settings → Bank SMS logging."),
    el("p", "Sample debit  ·  ₹320 spent via UPI", "sms-example"));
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
          "Amount",
          "Status",
          "Access through (IST)",
          "",
        ],
        orders.map((order) => [
          date(order.paid_at || order.created_at),
          order.plan_kind === "family"
            ? "Family yearly"
            : order.term === "yearly"
              ? "Personal yearly"
              : "Personal monthly",
          price(order.amount_paise),
          order.status === "paid" ? "Paid" : "Awaiting confirmation",
          date(order.access_until),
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
    el("span", "Questions about a payment?"),
    button("Get billing help", () => navigate("Support")),
  );
  out.append(help);
}
