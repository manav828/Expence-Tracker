import { handle, ownedKey } from "./index.ts";
const owner = "11111111-1111-4111-8111-111111111111";
const base = "https://cdn.example.org";
function check(value: unknown) {
  if (!value) throw Error("Unexpected result");
}
Deno.test("only the exact owner and CDN path are accepted", () => {
  const url = base + "/media/receipts/" + owner + "/" + crypto.randomUUID() +
    ".jpg";
  check(ownedKey(url, base, owner));
  for (
    const bad of [
      url + "?foo",
      url.replace(base, base + ".invalid"),
      url.replace(owner, crypto.randomUUID()),
      url.replace("receipts", ".."),
      url.replace("media/", ""),
      url + "/../a.jpg",
      url.replace(".jpg", ".svg"),
    ]
  ) check(!ownedKey(bad, base, owner));
});
Deno.test("authenticated image uploads and deletes use server signing", async () => {
  const old = globalThis.fetch;
  const config = {
    SUPABASE_URL: "https://test.invalid",
    SUPABASE_ANON_KEY: "test",
    R2_ACCOUNT_ID: "0".repeat(32),
    R2_BUCKET_NAME: "test",
    R2_RECEIPTS_BUCKET_NAME: "private-test",
    R2_ACCESS_KEY_ID: "test",
    R2_SECRET_ACCESS_KEY: "test",
    R2_PUBLIC_BASE_URL: base,
  };
  const previous = new Map(
    Object.keys(config).map((k) => [k, Deno.env.get(k)]),
  );
  try {
    for (const [k, v] of Object.entries(config)) Deno.env.set(k, v);
    let writes = 0;
    let shared = false;
    globalThis.fetch = (input, init) => {
      const req = new Request(input, init);
      if (req.url.endsWith("/auth/v1/user")) {
        return Promise.resolve(Response.json({ id: owner }));
      }
      if (req.url.includes("/rest/v1/")) {
        if (req.url.endsWith("/rpc/can_read_receipt")) {
          return Promise.resolve(Response.json(shared));
        }
        return Promise.resolve(Response.json(shared ? [{ id: owner }] : []));
      }
      check(req.headers.get("Authorization")?.startsWith("AWS4-HMAC-SHA256 "));
      check(
        req.url.includes("/private-test/media/receipts/" + owner + "/") ||
          req.url.includes(
            "/private-test/media/split-receipts/" + owner + "/" + owner + "/",
          ),
      );
      if (req.method === "PUT") {
        check(req.headers.get("cache-control") === "private, no-store");
      }
      writes++;
      return Promise.resolve(new Response(null, { status: 200 }));
    };
    const call = (body: BodyInit, folder = "private-receipts") =>
      handle(
        new Request(
          "https://test.invalid?folder=" + folder + "&group=" + owner,
          {
            method: "POST",
            body,
            headers: {
              authorization: "Bearer test",
              "Content-Type": typeof body === "string"
                ? "application/json"
                : "image/png",
            },
          },
        ),
      );
    check(
      (await handle(new Request("https://test.invalid", { method: "POST" })))
        .status === 401,
    );
    const img = new Uint8Array([137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 0]);
    check((await call(new Uint8Array(20))).status === 415);
    check((await call(img, "vaults")).status === 403);
    check((await call(img, "other")).status === 400);
    check((await call(new Uint8Array(10485761))).status === 413);
    check(writes === 0);
    const { url } = await (await call(img)).json();
    check(ownedKey(url, "r2-private:", owner));
    check((await call(img, "receipts")).status === 426);
    const read = (read: string) => call(JSON.stringify({ read }));
    const signed = new URL((await (await read(url)).json()).url);
    check(signed.searchParams.get("X-Amz-Expires") === "300");
    check(signed.searchParams.has("X-Amz-Signature"));
    check(signed.pathname.startsWith("/private-test/media/receipts/"));
    check((await read(url.replace(owner, crypto.randomUUID()))).status === 403);
    check((await read(url + "?x")).status === 403);
    Deno.env.set("R2_RECEIPTS_BUCKET_NAME", "test");
    check((await call(img)).status === 503);
    Deno.env.set("R2_RECEIPTS_BUCKET_NAME", "private-test");
    check(
      (await call(
        JSON.stringify({ delete: url.replace(owner, crypto.randomUUID()) }),
      )).status === 403,
    );
    check((await call(JSON.stringify({ delete: url }))).ok);
    check(writes === 2);
    check((await call(img, "private-split-receipts")).status === 403);
    shared = true;
    const other = url.replace(owner, crypto.randomUUID());
    check((await read(other)).ok);
    check((await call(JSON.stringify({ delete: other }))).status === 403);
    const split = await (await call(img, "private-split-receipts")).json();
    check((await read(split.url)).ok);
    check(
      (await read(split.url.replace("/" + owner + "/", "/../"))).status === 403,
    );
    check(writes === 3);
  } finally {
    globalThis.fetch = old;
    for (const [k, v] of previous) {
      if (v === undefined) Deno.env.delete(k);
      else Deno.env.set(k, v);
    }
  }
});
