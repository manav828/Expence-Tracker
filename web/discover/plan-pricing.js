import { supabaseUrl, publicKey } from "/console/config.js";

const money = new Intl.NumberFormat("en-IN", {
  style: "currency", currency: "INR", minimumFractionDigits: 0,
});
const format = (paise) => money.format(paise / 100);
const original = (plan) => Math.max(plan.original_paise ?? 0, plan.amount_paise);
function promotion(id, current, regular) {
  const offer = document.getElementById(id);
  if (!offer) return;
  offer.hidden = current >= regular;
  const del = offer.querySelector("del") ?? document.createElement("del");
  del.textContent = format(regular);
  offer.replaceChildren("Regular ", del);
}

try {
  const response = await fetch(supabaseUrl + "/rest/v1/rpc/membership_pricing", {
    method: "POST",
    headers: { apikey: publicKey, "Content-Type": "application/json" },
    body: "{}",
  });
  if (!response.ok) throw Error("Pricing unavailable");
  const prices = new Map((await response.json()).map((plan) => [plan.term, plan]));
  for (const term of ["monthly", "yearly"]) {
    const plan = prices.get(term);
    const label = document.getElementById("personal-" + term + "-price");
    if (!plan || !label) continue;
    label.textContent = format(plan.amount_paise);
    promotion("personal-" + term + "-offer", plan.amount_paise, original(plan));
  }
  const base = prices.get("family_base");
  const member = prices.get("family_member");
  const seats = document.getElementById("family-count");
  if (base && member && seats) {
    const update = () => {
      const count = Number(seats.value);
      const current = base.amount_paise + member.amount_paise * count;
      document.getElementById("family-price").value = format(current);
      promotion("family-offer", current, original(base) + original(member) * count);
    };
    const breakdown = document.getElementById("family-base-prices");
    breakdown.textContent = format(base.amount_paise) + " for you + " + format(member.amount_paise) + " per extra member yearly";
    breakdown.hidden = false;
    seats.addEventListener("change", update);
    update();
  }
} catch {
  // The app remains the source for prices if the public catalog is unavailable.
}
