const providers = {
  cashfree: { name: "Cashfree", keyLabel: "App ID", secretLabel: "Secret key" },
  razorpay: { name: "Razorpay", keyLabel: "Key ID", secretLabel: "Key secret" },
};

function pageUrl(provider) {
  const query = new URLSearchParams({ section: "payment-integration" });
  if (provider) query.set("gateway", provider);
  return location.pathname + "?" + query.toString();
}

const environmentLabel = (mode) => (mode === "live" ? "Live" : "Sandbox");
const statusLabel = (saved) =>
  saved?.active ? "Active" : saved ? "Configured" : "Setup required";

function providerStatus(saved, el) {
  return el("span", statusLabel(saved), saved?.active ? "gateway-status active" : "gateway-status");
}

function providerSwitch(provider, saved, ui) {
  const { el, button, rpc, refresh, notice } = ui;
  const { name } = providers[provider];
  const on = saved?.active === true;
  const control = button(on ? "On" : "Off", async () => {
    const message = on
      ? "Turn off " + name + " and pause new checkouts?"
      : "Route new payments to " + name + " (" + environmentLabel(saved.mode) + ")? Any other provider will turn off.";
    if (!confirm(message)) return;
    await rpc("console_set_gateway_active", {
      gateway_provider: provider,
      enabled: !on,
    });
    await refresh();
    notice(on ? "New checkouts are paused." : name + " is on for new payments.");
  }, "gateway-switch");
  control.setAttribute("role", "switch");
  control.setAttribute("aria-checked", String(on));
  control.setAttribute("aria-label", name + " for new payments");
  control.prepend(el("span", null, "gateway-switch-track"));
  control.disabled = !saved;
  return control;
}

function webhookPanel(ui, provider) {
  const { el, button, notice, supabaseUrl } = ui;
  const url = supabaseUrl + "/functions/v1/console-payment-events";
  const panel = el("section", null, "card gateway-webhooks");
  const address = el("div", null, "gateway-address");
  address.append(
    el("code", url),
    button("Copy webhook URL", async () => {
      await navigator.clipboard.writeText(url);
      notice("Webhook URL copied.");
    }),
  );
  const setup = el("details");
  setup.append(el("summary", "Webhook events and setup"));
  if (provider !== "razorpay") {
    setup.append(el("p", "Cashfree · Add this URL under Payment Gateway → Developers → Webhooks and under Subscriptions → Webhooks. Enable payment and refund events, plus SUBSCRIPTION_PAYMENT_SUCCESS, SUBSCRIPTION_PAYMENT_FAILED, SUBSCRIPTION_PAYMENT_CANCELLED, SUBSCRIPTION_STATUS_CHANGED and SUBSCRIPTION_AUTH_STATUS."));
  }
  if (provider !== "cashfree") {
    setup.append(
      el("p", "Razorpay · Set the same webhook secret in Razorpay and ExpenCircle. Enable the events used by your checkout."),
      el("p", "payment.captured, subscription.authenticated, subscription.activated, subscription.charged, subscription.cancelled, subscription.halted, subscription.paused, refund.processed", "gateway-events"),
    );
  }
  panel.append(el("h2", "Webhook endpoint"), address, setup);
  return panel;
}

function renderList(out, gateways, ui) {
  const { el, date } = ui;
  const list = el("section", null, "card gateway-list");
  const active = gateways.find((gateway) => gateway.active);
  const title = el("div", null, "gateway-list-title");
  title.append(
    el("h2", "Payment providers"),
    el("p", active
      ? providers[active.provider].name + " is active for new payments."
      : gateways.length
        ? "New checkouts are paused. Turn on a provider to resume."
        : "Set up a provider to manage new payments here."),
  );
  list.append(title);
  const rows = el("ul", null, "gateway-rows");
  for (const [provider, { name }] of Object.entries(providers)) {
    const saved = gateways.find((gateway) => gateway.provider === provider);
    const row = el("li", null, "gateway-row");
    const identity = el("div", null, "gateway-identity");
    const icon = el("span", name[0], "gateway-monogram " + provider);
    icon.setAttribute("aria-hidden", "true");
    identity.append(icon, el("strong", name));
    const details = el("div", null, "gateway-row-details");
    details.append(providerStatus(saved, el));
    if (saved) details.append(
      el("span", environmentLabel(saved.mode)),
      el("span", "Updated " + date(saved.updated_at)),
    );
    const edit = el("a", saved ? "Edit" : "Set up", "gateway-link");
    edit.href = pageUrl(provider);
    edit.setAttribute("aria-label", (saved ? "Edit " : "Set up ") + name);
    const actions = el("div", null, "gateway-row-actions");
    actions.append(providerSwitch(provider, saved, ui), edit);
    row.append(identity, details, actions);
    rows.append(row);
  }
  list.append(rows);
  out.append(list, webhookPanel(ui));
}

function secretField(form, provider, saved, name, label, revealField, ui) {
  const { el, button, rpc } = ui;
  const group = el("div", null, "gateway-secret-field");
  const fieldLabel = el("label", label);
  const input = el("input");
  input.type = "password";
  input.name = name;
  input.maxLength = 1024;
  input.autocomplete = "new-password";
  fieldLabel.append(input);
  group.append(fieldLabel);

  const value = el("output", null, "gateway-secret-value");
  value.hidden = true;
  let timer;
  const toggle = saved ? button("Show saved " + label.toLowerCase(), async () => {
    if (!value.hidden) {
      hide();
      return;
    }
    const { value: secret } = await rpc("console_gateway_credentials", {
      gateway_provider: provider,
      reveal_field: revealField,
    });
    if (!group.isConnected || document.hidden || form.elements.mode.value !== saved.mode) return;
    value.textContent = secret;
    value.hidden = false;
    toggle.textContent = "Hide saved " + label.toLowerCase();
    timer = setTimeout(hide, 30_000);
    window.addEventListener("pagehide", hide);
    document.addEventListener("visibilitychange", hide);
  }) : null;

  function hide() {
    clearTimeout(timer);
    window.removeEventListener("pagehide", hide);
    document.removeEventListener("visibilitychange", hide);
    value.textContent = "";
    value.hidden = true;
    if (toggle) toggle.textContent = "Show saved " + label.toLowerCase();
  }

  if (toggle) group.append(toggle, value);
  form.append(group);
  return (keepSaved) => {
    hide();
    input.placeholder = keepSaved ? "Leave blank to keep saved secret" : "Enter " + label.toLowerCase();
    input.required = !keepSaved;
    if (toggle) toggle.hidden = !keepSaved;
  };
}

async function renderEditor(out, provider, saved, ui) {
  const { el, rpc, notice, refresh } = ui;
  const { name, keyLabel, secretLabel } = providers[provider];
  const fields = saved
    ? await rpc("console_gateway_credentials", { gateway_provider: provider })
    : null;
  const editor = el("div", null, "gateway-editor");
  const back = el("a", "← Payment providers", "gateway-back");
  back.href = pageUrl();
  const panel = el("section", null, "card gateway-form-card");
  const heading = el("div", null, "gateway-form-title");
  heading.append(el("h2", name + " credentials"), providerStatus(saved, el));
  const form = el("form", null, "gateway-form");
  const modeLabel = el("label", "Environment");
  const mode = el("select");
  mode.name = "mode";
  for (const environment of ["sandbox", "live"]) {
    const option = el("option", environmentLabel(environment));
    option.value = environment;
    mode.append(option);
  }
  mode.value = saved?.mode || "sandbox";
  modeLabel.append(mode);
  const keyId = el("input");
  keyId.name = "keyId";
  keyId.type = "text";
  keyId.required = true;
  keyId.maxLength = 1024;
  keyId.autocomplete = "off";
  keyId.spellcheck = false;
  const keyLabelNode = el("label", keyLabel);
  keyLabelNode.append(keyId);
  form.append(modeLabel, keyLabelNode);
  const updateSecrets = [
    secretField(form, provider, saved, "apiSecret", secretLabel, "apiSecret", ui),
  ];
  if (provider === "razorpay") {
    updateSecrets.push(secretField(form, provider, saved, "webhookSecret", "Webhook secret", "webhookSecret", ui));
  } else {
    form.append(el("p", "Cashfree uses its API secret to validate webhook signatures.", "muted"));
  }
  const hint = el("p", null, "muted");
  const error = el("p", null, "gateway-form-error");
  error.setAttribute("role", "alert");
  const actions = el("div", null, "gateway-form-actions");
  const save = el("button", "Save credentials", "primary");
  save.type = "submit";
  actions.append(save);
  form.append(hint, error, actions);
  function updateMode() {
    const sameMode = saved?.mode === mode.value;
    keyId.value = sameMode ? fields?.keyId ?? "" : "";
    for (const update of updateSecrets) update(sameMode);
    for (const input of form.querySelectorAll('input[type="password"]')) input.value = "";
    hint.textContent = sameMode
      ? "Saved secrets can be viewed for 30 seconds. Each reveal is recorded in Activity."
      : "Enter the credentials for the selected environment.";
  }
  mode.addEventListener("change", updateMode);
  updateMode();
  form.onsubmit = async (event) => {
    event.preventDefault();
    error.textContent = "";
    const values = new FormData(form);
    save.disabled = true;
    try {
      await rpc("console_save_gateway", {
        gateway_provider: provider,
        gateway_mode: values.get("mode"),
        key_id: values.get("keyId"),
        api_secret: values.get("apiSecret") || null,
        webhook_secret: values.get("webhookSecret") || null,
      });
      if (!form.isConnected) return;
      await refresh();
      notice(name + " credentials saved.");
    } catch (err) {
      error.textContent = err.message;
    } finally {
      save.disabled = false;
    }
  };
  panel.append(heading, form);
  if (saved) {
    const activation = el("div", null, "gateway-activation");
    activation.append(
      el("p", "New payments"),
      providerSwitch(provider, saved, ui),
    );
    panel.append(activation);
  }
  editor.append(back, panel, webhookPanel(ui, provider));
  out.append(editor);
}

export async function renderPaymentIntegration(out, ui) {
  const gateways = await ui.rpc("console_gateway_status");
  const provider = new URLSearchParams(location.search).get("gateway");
  if (Object.hasOwn(providers, provider)) {
    await renderEditor(out, provider, gateways.find((gateway) => gateway.provider === provider), ui);
  } else {
    renderList(out, gateways, ui);
  }
}
