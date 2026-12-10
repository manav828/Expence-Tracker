(() => {
  const pendingScripts = new Map();
  function loadSdk(url) {
    if (!pendingScripts.has(url)) {
      pendingScripts.set(url, new Promise((resolve, reject) => {
        const script = document.createElement("script");
        script.src = url;
        script.onload = resolve;
        script.onerror = () => {
          pendingScripts.delete(url);
          script.remove();
          reject(new Error("Could not load payment checkout"));
        };
        document.head.append(script);
      }));
    }
    return pendingScripts.get(url);
  }

  async function cashfreeCheckout(session) {
    await loadSdk("https://sdk.cashfree.com/js/v3/cashfree.js");
    const dialog = document.createElement("dialog");
    const heading = document.createElement("h2");
    heading.textContent = "Authorize with Cashfree";
    heading.id = "membership-authorization-title";
    heading.style.cssText = "margin:0;font:600 16px system-ui";
    dialog.setAttribute("aria-labelledby", heading.id);
    dialog.style.cssText = "width:min(96vw,680px);padding:0;border:0;border-radius:16px;overflow:hidden;background:white;color:#092b22";
    const bar = document.createElement("div");
    bar.style.cssText = "display:flex;justify-content:space-between;align-items:center;padding:12px 16px;gap:12px;background:#edf7f0";
    const done = document.createElement("button");
    done.textContent = "Close and check status";
    done.style.cssText = "min-height:44px;padding:0 12px;color:#fff;background:#092b22;border:0;border-radius:10px";
    done.onclick = () => dialog.close();
    bar.append(heading, done);
    const frame = document.createElement("iframe");
    frame.name = "expencircle-cashfree-mandate";
    frame.title = "Cashfree subscription authorization";
    frame.allow = "payment";
    frame.style.cssText = "display:block;width:100%;height:min(75dvh,720px);border:0";
    dialog.append(bar, frame);
    document.body.append(dialog);
    try {
      const closed = new Promise((resolve) => dialog.addEventListener("close", resolve, { once: true }));
      dialog.showModal();
      const result = await window.Cashfree({ mode: session.gatewayMode })
        .subscriptionsCheckout({ subsSessionId: session.subsSessionId, redirectTarget: frame.name });
      if (result?.error) throw new Error("Cashfree could not open authorization");
      await closed;
    } finally {
      dialog.remove();
    }
  }

  async function razorpayCheckout(session) {
    await loadSdk("https://checkout.razorpay.com/v1/checkout.js");
    const mobile = navigator.userAgentData?.mobile ||
      /Android|iPhone|iPod/i.test(navigator.userAgent);
    return new Promise((resolve) => {
      let failed = false;
      const checkout = new window.Razorpay({
        key: session.key,
        ...(session.order_id
          ? { order_id: session.order_id, amount: session.amount, currency: session.currency }
          : { subscription_id: session.subscriptionId }),
        name: "ExpenCircle",
        theme: { color: "#006948" },
        ...(mobile ? {
          config: {
            display: { hide: [{ method: "upi", flows: ["qr", "collect"] }] },
          },
        } : {}),
        handler: (payment) => resolve({ status: "submitted", payment }),
        modal: { ondismiss: () => resolve({ status: failed ? "failed" : "dismissed" }) },
      });
      checkout.on("payment.failed", () => { failed = true; });
      checkout.open();
    });
  }

  window.expenCircleMembershipCheckout = async (session) => {
    if (session.provider === "cashfree" && session.subsSessionId) {
      await cashfreeCheckout(session);
    } else if (session.provider === "razorpay" && session.key &&
               (session.order_id || session.subscriptionId)) {
      return razorpayCheckout(session);
    } else {
      throw new Error("Payment authorization is unavailable");
    }
    return null;
  };
})();
